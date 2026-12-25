# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "hxruby/generators/adopt"
require "hxruby/generators/controller"
require "hxruby/generators/mailer"
require "hxruby/generators/scaffold"

# The names with a namespace, and the options that each generator must read the
# same way. Rails runs the generated code in scripts/ci/scaffold-cli-smoke.js,
# action-mailer-smoke.js and scaffold-browser.js.
class NamespacesAndOptionsTest < Minitest::Test
  Generators = HXRuby::Generators
  Error = Generators::Error
  # Each part of a name becomes a directory, a Haxe package and a Ruby constant.
  WRONG_NAMES = ["Admin::../Evil", "../evil::Post", "/etc::Post", "Class::Post", "Admin'::Post", "Admin::Post;system('id')", "Admin::Post\"", "Admin::\#{1}"].freeze

  def setup
    @root = Dir.mktmpdir("hxruby-names.")
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_a_wrong_name_writes_nothing
    write("db/schema.rb", schema("admin_posts"))
    before = files
    WRONG_NAMES.each do |name|
      [
        -> { generate(:Controller, name, "index", "--templates") },
        -> { generate(:Mailer, name) },
        -> { generate(:Scaffold, "--model", name, "title:string!") },
        -> { generate(:Adopt, "--schema", "--models", name) },
      ].each { |run| assert_raises(Error, name, &run) }
      assert_equal before, files, name
    end
  end

  def test_a_haxe_keyword_as_namespace_is_named_in_the_message
    error = assert_raises(Error) { generate(:Controller, "Class::Posts", "index") }
    assert_equal 'The namespace "class" of PostsController cannot be a Haxe package. Use another name.', error.message
  end

  def test_a_controller_prints_the_routes_for_the_owner_of_the_route_file
    output = generate(:Controller, "Admin::Posts", "index", "new", "--templates")
    assert_includes output, "to config/routes.rb"
    assert_includes output, "  namespace :admin do\n    get \"posts/index\"\n    get \"posts/new\"\n  end\n"
    write("src_haxe/routes/AppRoutes.hx", "// routes\n")
    output = generate(:Controller, "Admin::Posts", "archive", "new", "show", "--model", "Admin::Post")
    assert_includes output, "  namespace(\"admin\", {\n    get(\"posts/archive\", to(controllers.admin.PostsController, archive));\n    " \
      "resources(models.admin.Post, controllers.admin.PostsController, {only: [newAction, show]});\n  });\n"
    refute_includes generate(:Controller, "Posts", "index", "--routes", "none"), "Add the routes"
  end

  # Rails calls the method `new`. The generator wrote `newValue`, which no route calls.
  def test_the_new_action_has_its_name_in_ruby
    generate(:Controller, "Posts", "new", "--templates")
    assert_includes read("src_haxe/controllers/PostsController.hx"), "\t@:native(\"new\")\n\tpublic function newAction() {\n\t\trenderView(NewView,"
    assert_includes read("src_haxe/views/posts/NewView.hx"), '@:railsTemplate("controllers/posts/new")'
  end

  def test_a_namespaced_mailer_has_the_paths_of_rails
    generate(:Mailer, "Admin::Notice", "sent")
    assert_includes read("src_haxe/mailers/admin/NoticeMailer.hx"), "package mailers.admin;"
    assert_includes read("src_haxe/views/admin/notice_mailer/SentEmailHtmlView.hx"), '@:railsTemplate("admin/notice_mailer/sent")'
    assert_includes read("src_haxe/views/admin/notice_mailer/SentEmailTextView.hx"), '@:railsTemplate("admin/notice_mailer/sent.text.erb")'
    assert_includes read("src_haxe/previews/admin/NoticeMailerPreview.hx"), "package previews.admin;"
    assert_includes read("test_haxe/mailers/admin/NoticeMailerHaxeTest.hx"), '@:railsTest("mailers/admin/notice_mailer_haxe_test")'
  end

  # Haxe does not compile two types of one package with the same name.
  def test_a_second_mailer_with_the_same_action_has_its_own_params_type
    generate(:Mailer, "User")
    generate(:Mailer, "News")
    2.times { generate(:Mailer, "User") }
    assert_includes read("src_haxe/mailers/UserMailer.hx"), "typedef WelcomeMailerParams ="
    assert_includes read("src_haxe/mailers/NewsMailer.hx"), "@:railsMailerParams(NewsWelcomeMailerParams)"
  end

  # The output of earlier releases.
  def test_names_without_a_namespace_keep_their_paths
    generate(:Mailer, "User")
    generate(:Mailer, "admin/notice")
    generate(:Controller, "admin/reports", "index", "--templates")
    assert_includes read("src_haxe/views/user_mailer/WelcomeEmailHtmlView.hx"), '@:railsTemplate("mailers/user_mailer/welcome")'
    assert_includes read("src_haxe/mailers/AdminNoticeMailer.hx"), "package mailers;"
    assert_includes read("src_haxe/views/admin_reports/IndexView.hx"), '@:railsTemplate("controllers/admin_reports/index")'
  end

  def test_rails_views_have_the_path_that_rails_looks_up
    generate(:Controller, "Admin::Posts", "index", "--templates", "--rails-views")
    generate(:Mailer, "User", "--rails-views")
    generate(:Scaffold, "--model", "Admin::Tag", "name:string!", "--controller", "--hotwire", "--rails-views")
    assert_equal %w[
      admin/posts/index
      admin/tags/_form admin/tags/_tag admin/tags/_tag_row admin/tags/edit admin/tags/index admin/tags/new admin/tags/show
      user_mailer/welcome user_mailer/welcome.text.erb
    ], files.values.filter_map { |text| text[/@:railsTemplate\("([^"]+)"\)/, 1] }.sort
  end

  def test_rails_views_do_not_take_the_place_of_a_view_of_the_app
    write("app/views/tags/show.html.haml", "%p mine\n")
    write("app/views/user_mailer/welcome.text.erb", "mine\n")
    before = files
    [
      -> { generate(:Controller, "Tags", "show", "--templates", "--rails-views") },
      -> { generate(:Mailer, "User", "--rails-views") },
      -> { generate(:Scaffold, "--model", "Tag", "name:string!", "--controller", "--rails-views") },
    ].each { |run| assert_match(/The app has its own view app\/views\/(tags\/show.html.haml|user_mailer\/welcome.text.erb)\./, assert_raises(Error, &run).message) }
    assert_equal before, files
  end

  def test_the_form_says_why_a_json_column_has_no_input
    generate(:Scaffold, "--model", "Admin::Tag", "name:string!", "prefs:json", "--controller")
    assert_includes read("src_haxe/views/admin/tags/FormView.hx"), "// No input for `prefs`, because TagPrefs has no keys yet."
    assert_includes read("src_haxe/views/admin/tags/FormView.hx"), '`<input name="admin_tag[prefs][note]" />`'
    refute_includes read("src_haxe/views/admin/tags/ShowView.hx"), "No input"
  end

  def test_adopt_writes_a_namespaced_model_with_a_typedef_for_json
    write("db/schema.rb", schema("admin_posts", "t.jsonb \"meta\"", "t.json \"opts\", null: false", "t.string \"title\", null: false"))
    write("app/models/admin/post.rb", "class Admin::Post < ApplicationRecord\nend\n")
    assert_includes generate(:Adopt, "--schema", "--discover"), "table: admin_posts -> models.admin.Post\n"
    generate(:Adopt, "--schema", "--models", "admin/post")
    source = read("src_haxe/models/admin/Post.hx")
    ["package models.admin;", "// Runtime owner: app/models/admin/post.rb and", "@:railsModel(\"admin_posts\")\nextern class Post extends rails.active_record.Base<Post>",
     "\t@:railsColumn({dbType: \"jsonb\"})\n\tpublic var meta:Null<PostMeta>;", "public var opts:PostOpts;", "typedef PostMeta = {}", "typedef PostOpts = {}"].each do |expected|
      assert_includes source, expected
    end
    refute_includes source, "Dynamic"
  end

  # The names and the types of earlier releases.
  def test_adopt_keeps_the_flat_name_and_allow_dynamic
    write("db/schema.rb", schema("admin_posts", "t.json \"meta\""))
    write("app/models/admin/post.rb", "class Admin::Post < ApplicationRecord\nend\n")
    generate(:Adopt, "--schema", "--models", "AdminPost", "--allow-dynamic")
    assert_includes read("src_haxe/models/AdminPost.hx"), "public var meta:Null<Dynamic>;"
    refute_includes read("src_haxe/models/AdminPost.hx"), "typedef AdminPostMeta"
  end

  # `bin/rails generate ... --pretend`: the checks and the list, and no change.
  def test_pretend_reports_each_file_and_changes_none
    write("config/routes.rb", "Rails.application.routes.draw do\nend\n")
    generate(:Mailer, "User")
    before = files
    seen = pretend { generate(:Scaffold, "--model", "Tag", "name:string!", "--controller", "--hotwire") }
    assert_equal before, files
    assert_includes seen, [:create, "src_haxe/models/Tag.hx"]
    assert_includes pretend { generate(:Mailer, "User") }, [:identical, "src_haxe/mailers/UserMailer.hx"]
    write("src_haxe/mailers/UserMailer.hx", "// mine\n")
    assert_raises(Error) { pretend { generate(:Mailer, "User") } }
    assert_empty Dir.glob("src_haxe/{models,controllers}", base: @root)
    assert_raises(Error) { pretend { generate(:Adopt, "--migrations", "--recover") } }
    refute Generators::Common.pretend?
  end

  private

  def pretend(&block)
    seen = []
    Generators::Common.with_report(->(status, path) { seen << [status, path] }, pretend: true, &block)
    seen
  end

  def generate(name, *arguments)
    capture_io { Generators.const_get(name).run([*arguments, "--output", @root]) }.first
  end

  def schema(table, *columns)
    "ActiveRecord::Schema[8.0].define(version: 1) do\n  create_table \"#{table}\", force: :cascade do |t|\n#{columns.map { |column| "    #{column}\n" }.join}  end\nend\n"
  end

  def read(path) = File.read(File.join(@root, path))

  def write(path, text)
    FileUtils.mkdir_p(File.dirname(File.join(@root, path)))
    File.write(File.join(@root, path), text)
  end

  def files
    Dir.glob("**/*", File::FNM_DOTMATCH, base: @root).select { |path| File.file?(File.join(@root, path)) }.to_h { |path| [path, read(path)] }
  end
end
