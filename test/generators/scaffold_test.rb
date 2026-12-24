# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"
require "hxruby/generators/model"
require "hxruby/generators/scaffold"

# What a scaffold does with the files of an app. The generated code itself is
# compiled and run by Rails in scripts/ci/scaffold-cli-smoke.js.
class ScaffoldTest < Minitest::Test
  Error = HXRuby::Generators::Error
  APP_ROUTES = "src_haxe/routes/AppRoutes.hx"

  def setup
    @root = Dir.mktmpdir("hxruby-scaffold.")
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_a_second_run_changes_nothing
    scaffold("Trip", "title:string!", "city:references")
    before = files
    scaffold("Trip", "title:string!", "city:references")
    assert_equal before, files
  end

  def test_a_changed_file_stops_the_run_before_the_first_write
    scaffold("Trip", "title:string!")
    append("src_haxe/views/trips/FormView.hx")
    append("src_haxe/controllers/TripsController.hx")
    before = files
    error = assert_raises(Error) { scaffold("Trip", "title:string!") }
    assert_includes error.message, "2 file(s) are not as RailsHx wrote them"
    assert_includes error.message, "FormView.hx"
    assert_includes error.message, "TripsController.hx"
    assert_equal before, files
  end

  def test_new_fields_name_the_migration_that_adds_them
    create = ->(fields) { capture_io { HXRuby::Generators::Model.run(["Trip", "title:string!", *fields, "--output", @root]) }.first }
    create.call([])
    before = files
    error = assert_raises(Error) { create.call(["price:decimal{10,2}", "city:references"]) }
    assert_includes error.message, "bin/rails generate hxruby:migration AddPriceAndCityToTrips 'price:decimal{10,2}' city:references"
    assert_equal before, files
    create.call(["price:decimal{10,2}", "--force"])
    assert_includes read("src_haxe/migrations/CreateTrips.hx"), "price"
  end

  def test_a_migration_has_the_version_of_the_installed_rails
    write("Gemfile.lock", "GEM\n  specs:\n    activerecord (8.1.4.1)\n")
    scaffold("Trip", "title:string!")
    assert_includes read("src_haxe/migrations/CreateTrips.hx"), 'version: "8.1"'
  end

  def test_the_route_files_that_railshx_wrote_get_the_new_route
    scaffold("Category", "title:string!")
    notices = scaffold("Admin::Category", "title:string!")
    scaffold("Trip", "title:string!")
    routes = read(APP_ROUTES)
    assert_includes routes, "\t\tresources(Category, CategoriesController);\n\t\tnamespace(\"admin\", { resources(models.admin.Category, controllers.admin.CategoriesController); });\n\t\tresources(Trip, TripsController);\n"
    assert_includes notices, "Added `namespace("
    assert_equal routes.scan(/^import .*$/).sort, routes.scan(/^import .*$/)
    assert_includes read("src_haxe/routes/Routes.hx"), "public static function editAdminCategoryPath(id:RouteParam):String;"
  end

  # The user owns these lines, so the scaffold only prints what to write.
  def test_a_route_file_changed_by_hand_stays
    scaffold("Category", "title:string!")
    append(APP_ROUTES)
    before = read(APP_ROUTES)
    ["--force", "--routes=haxe"].each do |option|
      notices = scaffold("Trip", "title:string!", option)
      assert_equal before, read(APP_ROUTES)
      assert_includes notices, "this line to its `routes` block: resources(Trip, TripsController);"
    end
  end

  def test_rails_routes_get_lines_below_the_marker_and_lose_none
    write("config/routes.rb", "Rails.application.routes.draw do\n  resources :todos, only: [:index, :create]\nend\n")
    scaffold("Admin::Trip", "title:string!")
    notices = scaffold("Todo", "title:string!")
    assert_includes notices, "Replace `resources :todos, only: [:index, :create]` with `resources :todos` in config/routes.rb."
    expected = "Rails.application.routes.draw do\n  # RailsHx pages (added by hxruby:scaffold).\n  namespace :admin do\n    resources :trips\n  end\n  resources :todos, only: [:index, :create]\nend\n"
    assert_equal expected, read("config/routes.rb")
    refute File.exist?(File.join(@root, APP_ROUTES))
  end

  def test_the_reasons_for_a_scaffold_without_pages
    write("config/application.rb", "config.api_only = true\n")
    assert_includes scaffold("Trip", "title:string!"), "this app is API-only"
    assert_raises(Error) { scaffold("City", "title:string!", "--controller") }
    File.delete(File.join(@root, "config/application.rb"))
    assert_includes scaffold("Empty"), "the form needs at least one field"
    assert_includes scaffold("Job", "build:integer"), 'the field name "build" is a model function'
    assert_includes scaffold("Setup", "settings:json!"), "the form has no input for settings"
    scaffold("Quiet", "title:string!", "--skip-controller")
    assert_empty Dir.glob("src_haxe/{controllers,views}/**/*.hx", base: @root)
  end

  def test_a_column_can_have_the_name_of_a_query
    scaffold("Step", "name:string!", "order:integer", "count:integer", "last:string")
    scaffold("Task", "step:references!")
    assert_includes read("src_haxe/controllers/TasksController.hx"), "Step.all().order(Step.f.name.asc())"
    test = read("test_haxe/controllers/StepsControllerHaxeTest.hx")
    assert_includes test, "Step.all().count()"
    assert_includes test, "Step.all().last().id"
  end

  # A shell has a PATH, and `rake hxruby:gen:template` wrote to it.
  def test_gen_template_does_not_take_the_path_of_the_shell
    script = 'require "rake"; require "hxruby/tasks"; Rake::Task["hxruby:gen:template"].invoke'
    lib = File.expand_path("../../lib", __dir__)
    _output, error, status = Open3.capture3(RbConfig.ruby, "-I", lib, "-e", script, chdir: @root)
    refute status.success?
    assert_includes error, "PATH="
    assert_empty Dir.children(@root)
  end

  private

  def scaffold(model, *arguments)
    capture_io { HXRuby::Generators::Scaffold.run(["--model", model, *arguments, "--output", @root]) }.first
  end

  def read(path) = File.read(File.join(@root, path))

  def write(path, text)
    FileUtils.mkdir_p(File.dirname(File.join(@root, path)))
    File.write(File.join(@root, path), text)
  end

  def append(path) = write(path, "#{read(path)}// mine\n")

  def files
    Dir.glob("**/*", File::FNM_DOTMATCH, base: @root).select { |path| File.file?(File.join(@root, path)) }.to_h { |path| [path, read(path)] }
  end
end
