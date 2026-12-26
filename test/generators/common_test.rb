# frozen_string_literal: true

ENV["MT_NO_PLUGINS"] = "1"

require "json"
require "minitest/autorun"
require "tmpdir"
require_relative "../../lib/hxruby/generators/common"

original_verbose = $VERBOSE
begin
  $VERBOSE = nil
  require_relative "../../lib/hxruby/tasks"
ensure
  $VERBOSE = original_verbose
end

class HXRubyGeneratorCommonTest < Minitest::Test
  COMPILER_SOURCE = HXRuby::Generators::Common::COMPILER_SOURCE

  def setup
    @tmp = Dir.mktmpdir("hxruby-generator-common.")
    @root = File.join(@tmp, "app")
    FileUtils.mkdir_p(@root)
  end

  def teardown
    FileUtils.rm_rf(@tmp)
  end

  # A write that fails must leave the old file, and no other file next to it.
  def test_a_failed_write_keeps_the_old_file
    path = File.join(@root, "todo.hx")
    File.write(path, "old")
    broken = Object.new
    def broken.to_s = raise(IOError, "disk full")

    assert_raises(IOError) { HXRuby::Generators::Common.write_without_following_symlinks(path, broken) }
    assert_equal "old", File.read(path)
    assert_equal ["todo.hx"], Dir.children(@root)
  end

  def test_a_write_keeps_the_mode_of_the_file
    path = File.join(@root, "todo.hx")
    File.write(path, "old")
    File.chmod(0o640, path)
    HXRuby::Generators::Common.write_without_following_symlinks(path, "new")
    assert_equal ["new", 0o640], [File.read(path), File.stat(path).mode & 0o777]

    HXRuby::Generators::Common.write_without_following_symlinks(path, "new", executable: true)
    assert_equal 0o755, File.stat(path).mode & 0o777
    fresh = File.join(@root, "fresh.hx")
    HXRuby::Generators::Common.write_without_following_symlinks(fresh, "new")
    assert_equal 0o666 & ~File.umask, File.stat(fresh).mode & 0o777
    assert_equal %w[fresh.hx todo.hx], Dir.children(@root).sort
  end

  def test_a_write_refuses_a_symlink
    target = File.join(@tmp, "target")
    File.write(target, "old")
    link = File.join(@root, "link")
    File.symlink(target, link)
    assert_raises(HXRuby::Generators::Error) { HXRuby::Generators::Common.write_without_following_symlinks(link, "new") }
    assert_equal "old", File.read(target)
  end

  # Haxe refuses the JSON escapes `\b` and `\f`.
  def test_haxe_string_writes_escapes_that_haxe_has
    assert_equal '"a\\u0008\\u000c\\n\\\\b\\"é"', HXRuby::Generators::Common.haxe_string("a\b\f\n\\b\"é")
  end

  def test_schema_defaults_are_the_values_of_the_column
    texts = ["Hello, world", 'say "hi"', "it's", 'a\\b', "line\nend", "\#{x}", "é \u{1F600}", "", "null: false"]
    columns = texts.each_with_index.map { |text, index| "    t.string \"text_#{index}\", default: #{text.inspect}, null: false" }
    columns << "    t.integer \"count\", default: -3" << "    t.boolean \"done\", default: false, null: false"
    columns << "    t.datetime \"at\", default: -> { \"now(), 1\" }" << "    t.string \"none\""
    schema = File.join(@root, "schema.rb")
    File.write(schema, "ActiveRecord::Schema[8.1].define(version: 1) do\n  create_table \"notes\" do |t|\n#{columns.join("\n")}\n  end\nend\n")

    table = HXRuby::Generators::Adopt::SchemaParser.new(schema, allow_dynamic: false).inventory.fetch(:tables).first
    defaults = table.fetch(:columns).reject { |column| column[:primary_key] }.map { |column| column.fetch(:default_haxe) }
    assert_equal texts.map { |text| HXRuby::Generators::Common.haxe_string(text) } + ["-3", "false", nil, nil], defaults
  end

  # `RAILS` is one program, whose path can contain a space, or a command.
  def test_the_rails_command_can_have_arguments
    old = ENV["RAILS"]
    program = File.join(@root, "my rails")
    File.write(program, "")
    { program => program.shellescape, "bundle exec rails" => "bundle exec rails", "bin/rails; id" => "bin/rails\\; id" }.each do |given, shell|
      ENV["RAILS"] = given
      assert_equal shell, HXRuby::Tasks.send(:rails_shell_command)
    end
  ensure
    ENV["RAILS"] = old
  end

  # Rails' `next_migration_number`: the current UTC time, or the highest
  # existing version plus one when that is not lower.
  def test_next_migration_timestamp_is_the_current_time_in_an_app_without_migrations
    now = Time.utc(2026, 12, 9, 10, 11, 12)

    assert_equal "20261209101112", HXRuby::Generators::Common.next_migration_timestamp(@root, ["src_haxe"], now: now)
  end

  def test_next_migration_timestamp_is_after_every_ruby_and_haxe_migration
    now = Time.utc(2026, 12, 9, 10, 11, 12)
    FileUtils.mkdir_p(File.join(@root, "db", "migrate"))
    FileUtils.mkdir_p(File.join(@root, "src_haxe", "migrations"))
    File.write(File.join(@root, "db", "migrate", "20200101000000_create_old.rb"), "")
    assert_equal "20261209101112", HXRuby::Generators::Common.next_migration_timestamp(@root, ["src_haxe"], now: now)

    # A version of the same second, then a Haxe source with no Ruby file yet.
    File.write(File.join(@root, "db", "migrate", "20261209101112_create_todos.rb"), "")
    assert_equal "20261209101113", HXRuby::Generators::Common.next_migration_timestamp(@root, ["src_haxe"], now: now)
    File.write(File.join(@root, "src_haxe", "migrations", "CreateNotes.hx"), "@:railsMigration({\n\ttimestamp: \"20261209101113\",\n})\n")
    assert_equal "20261209101114", HXRuby::Generators::Common.next_migration_timestamp(@root, ["src_haxe"], now: now)
    assert_equal %w[20200101000000 20261209101112 20261209101113], HXRuby::Generators::Common.used_migration_timestamps(@root, ["src_haxe"]).sort
  end

  def test_regular_output_remains_manifest_owned_and_cleanable
    output = File.join(@root, "generated", "owned.rb")

    HXRuby::Generators::Common.write_file(
      output,
      "class Owned; end\n",
      root: @root,
      kind: "ruby",
      source: COMPILER_SOURCE
    )

    assert_equal "class Owned; end\n", File.read(output)
    assert HXRuby::Generators::Common.owned_file?(output, @root)
    HXRuby::Generators::Common.clean_owned_outputs(@root)
    refute_path_exists output
  end

  def test_modified_manifest_output_requires_force_before_rewrite
    output = File.join(@root, "generated", "owned.rb")
    HXRuby::Generators::Common.write_file(output, "class Original; end\n", root: @root, kind: "ruby", source: "test")
    File.write(output, "class HandEdited; end\n")

    error = assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.write_file(output, "class Replacement; end\n", root: @root, kind: "ruby", source: "test")
    end

    assert_match(/modified RailsHx output/, error.message)
    assert_equal "class HandEdited; end\n", File.read(output)

    HXRuby::Generators::Common.write_file(
      output,
      "class Replacement; end\n",
      force: true,
      root: @root,
      kind: "ruby",
      source: "test"
    )
    assert_equal "class Replacement; end\n", File.read(output)
  end

  def test_clean_refuses_checksum_drift_before_deleting_any_output
    unchanged = File.join(@root, "generated", "unchanged.rb")
    changed = File.join(@root, "generated", "changed.rb")
    HXRuby::Generators::Common.write_file(unchanged, "unchanged\n", root: @root, source: COMPILER_SOURCE)
    HXRuby::Generators::Common.write_file(changed, "original\n", root: @root, source: COMPILER_SOURCE)
    File.write(changed, "hand edited\n")

    error = assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.clean_owned_outputs(@root)
    end

    assert_match(/modified RailsHx output/, error.message)
    assert_equal "unchanged\n", File.read(unchanged)
    assert_equal "hand edited\n", File.read(changed)
    assert_equal 2, HXRuby::Generators::Common.read_manifest(@root).fetch("outputs").length
  end

  def test_unknown_manifest_version_fails_before_write_or_clean
    output = File.join(@root, "generated", "owned.rb")
    HXRuby::Generators::Common.write_file(output, "before\n", root: @root, source: "test")
    manifest_path = File.join(@root, ".railshx", "manifest.json")
    manifest = JSON.parse(File.read(manifest_path))
    manifest["version"] = 2
    File.write(manifest_path, JSON.pretty_generate(manifest) + "\n")
    manifest_before = File.read(manifest_path)

    write_error = assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.write_file(output, "after\n", force: true, root: @root, source: "test")
    end
    clean_error = assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.clean_owned_outputs(@root)
    end

    assert_match(/Unsupported RailsHx manifest version 2/, write_error.message)
    assert_match(/Unsupported RailsHx manifest version 2/, clean_error.message)
    assert_equal "before\n", File.read(output)
    assert_equal manifest_before, File.read(manifest_path)
  end

  def test_missing_manifest_version_is_not_silently_assumed
    manifest_path = File.join(@root, ".railshx", "manifest.json")
    FileUtils.mkdir_p(File.dirname(manifest_path))
    File.write(manifest_path, JSON.pretty_generate({ "outputs" => [] }) + "\n")

    error = assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.read_manifest(@root)
    end

    assert_match(/Unsupported RailsHx manifest version nil/, error.message)
  end

  # The compiler reads the same file (RailsOwnershipManifest.hx). Both readers
  # run these cases, so a rule that only one of them checks fails a test.
  MANIFEST_CONTRACT = File.expand_path("../rails_output_ownership/manifest_contract.json", __dir__)

  def test_manifest_reader_matches_the_shared_manifest_contract
    contract = JSON.parse(File.read(MANIFEST_CONTRACT))
    manifest_path = File.join(@root, ".railshx", "manifest.json")
    FileUtils.mkdir_p(File.dirname(manifest_path))
    contract.fetch("valid").each do |item|
      File.write(manifest_path, manifest_contract_text(item))
      outputs = HXRuby::Generators::Common.read_manifest(@root).fetch("outputs").map { |entry| entry.fetch("output") }
      assert_equal item.fetch("outputs"), outputs, item.fetch("name")
    end
    contract.fetch("invalid").each do |item|
      File.write(manifest_path, manifest_contract_text(item))
      error = assert_raises(HXRuby::Generators::Error, item.fetch("name")) do
        HXRuby::Generators::Common.read_manifest(@root)
      end
      assert_includes error.message, item.fetch("message"), item.fetch("name")
    end
    contract.fetch("transferredMigrations").each do |item|
      File.write(manifest_path, manifest_contract_text(item))
      manifest = HXRuby::Generators::Common.read_manifest(@root)
      assert_equal item.fetch("transferred"), HXRuby::Generators::Common.transferred_migration_outputs(manifest), item.fetch("name")
    end
  end

  # `hxruby:doctor` and `hxruby:check` name each problem in the same words.
  def test_diagnosis_matches_the_shared_manifest_contract
    contract = JSON.parse(File.read(MANIFEST_CONTRACT))
    contract.fetch("valid").each do |item|
      errors, _warnings, harmless = diagnose(manifest_contract_text(item))
      assert_equal [[], []], [errors, harmless], item.fetch("name")
      assert_match(/tracks #{item.fetch("outputs").length} outputs/, provenance, item.fetch("name"))
    end
    contract.fetch("invalid").each do |item|
      errors, _warnings, harmless = diagnose(manifest_contract_text(item))
      problems = errors + harmless
      assert_equal 1, problems.length, item.fetch("name")
      assert_includes problems.first, item.fetch("message"), item.fetch("name")
      assert_match(/Restore the file|Keep one entry|Correct or remove/, problems.first, "#{item.fetch("name")}: a next step")
      # The summary must not raise for a file that another line reports.
      provenance
    end
  end

  # `hxruby:check` was green for these with a build that does not read the
  # manifest, so they are warnings. The other shapes were errors, or can hide
  # an edited file.
  def test_check_fails_only_for_manifest_problems_that_are_not_harmless
    File.write(File.join(@root, "a.rb"), "a\n")
    sha256 = Digest::SHA256.hexdigest("a\n")
    generated = { "output" => "a.rb", "kind" => "route_extern", "source" => "hxruby:routes", "sha256" => sha256 }
    scaffold = { "output" => "gone.hx", "source" => "hxruby:install", "sha256" => "0" * 64 }
    {
      "an equal repeat" => [[generated, generated], :harmless],
      "a scaffold listed twice" => [[scaffold, scaffold.merge("sha256" => "1" * 64)], :harmless],
      "a deleted scaffold without a checksum" => [[scaffold.merge("sha256" => nil)], :harmless],
      "a repeat with another checksum" => [[generated, generated.merge("sha256" => "0" * 64)], :error],
      "a present file without a checksum" => [[generated.merge("sha256" => nil)], :error],
      "a missing output without a checksum" => [[generated.merge("output" => "gone.rb", "sha256" => nil)], :error],
      "a backslash" => [[generated.merge("output" => "src_haxe\\Routes.hx")], :error],
    }.each do |name, (entries, expected)|
      errors, warnings, harmless = diagnose(JSON.generate("version" => 1, "outputs" => entries))
      assert_equal expected == :error ? [1, 0, 0] : [0, 0, 1], [errors, warnings, harmless].map(&:length), name

      _stdout, stderr = capture_io do
        Dir.chdir(@root) do
          if expected == :error
            assert_raises(SystemExit, name) { HXRuby::Tasks.refuse_invalid_manifest }
          else
            HXRuby::Tasks.refuse_invalid_manifest
            HXRuby::Tasks.validate_generated_artifacts_for_check
          end
        end
      end
      assert_match(/\A\[hxruby:check\] #{expected == :error ? "ERROR" : "WARN"}: Invalid RailsHx manifest /, stderr, name)
    end
  end

  # Releases v1.26.1 to v1.43.4 listed such a file twice. The file has the
  # second checksum, and the check stopped with "edited outside RailsHx".
  def test_a_released_repeat_is_not_an_edited_file
    entry = { "output" => "a.rb", "kind" => "ruby_source", "source" => COMPILER_SOURCE }
    text = JSON.generate("version" => 1, "outputs" => ["first\n", "second\n"].map { |content| entry.merge("sha256" => Digest::SHA256.hexdigest(content)) })
    ["first\n", "second\n"].each do |content|
      File.write(File.join(@root, "a.rb"), content)
      errors, warnings, harmless, notes = diagnose(text)
      assert_equal [[], [], []], [errors, warnings, harmless]
      assert_equal ["manifest .railshx/manifest.json lists a.rb more than once, as releases v1.26.1 to v1.43.4 wrote it; the next compile (bundle exec rake hxruby:compile) records it once"], notes
      Dir.chdir(@root) { assert_empty HXRuby::Tasks.hand_edited_outputs(".railshx/manifest.json") }
    end

    File.write(File.join(@root, "a.rb"), "edited\n")
    assert_match(/checksum drifted: a\.rb/, diagnose(text)[1].join)
    Dir.chdir(@root) { assert_equal ["a.rb"], HXRuby::Tasks.hand_edited_outputs(".railshx/manifest.json") }
  end

  # On Unix a file name can hold a backslash. The entry of such a file made
  # every later command refuse the manifest.
  def test_an_output_path_that_the_manifest_cannot_hold_is_refused_before_the_write
    path = File.join(@root, "src_haxe", "a\\b", "Routes.hx")
    writers = {
      "a generator" => -> { HXRuby::Generators::Common.write_file(path, "class Routes {}\n", root: @root, source: "hxruby:routes") },
      "hxruby:routes" => -> { HXRuby::Tasks.write_route_extern_atomically(path, "class Routes {}\n") },
    }
    writers.each do |name, write|
      error = assert_raises(HXRuby::Generators::Error, name) { write.call }
      assert_includes error.message, "the output path must use forward-slash relative paths. No file was written", name
      assert_empty Dir.children(@root), name
    end
  end

  # The manifest is UTF-8 on every machine. A container without a locale gives
  # Ruby the US-ASCII default encoding, and a non-ASCII view path then stopped
  # every generator with an encoding exception.
  def test_manifest_reader_does_not_depend_on_the_locale
    manifest_path = File.join(@root, ".railshx", "manifest.json")
    FileUtils.mkdir_p(File.dirname(manifest_path))
    output = "app/views/caf\u00e9/_menu.html.erb"
    File.write(manifest_path, JSON.generate("version" => 1, "outputs" => [{ "output" => output, "sha256" => "0" * 64 }]))
    script = 'require "hxruby/tasks"; $stdout.binmode; ' \
      'print HXRuby::Generators::Common.read_manifest(ARGV.fetch(0)).fetch("outputs").first.fetch("output"); ' \
      'HXRuby::Tasks.diagnose_manifest_outputs(File.join(ARGV.fetch(0), ".railshx", "manifest.json"))'

    stdout, stderr, status = Open3.capture3(
      { "LC_ALL" => "C", "LANG" => "C", "RUBYOPT" => nil },
      RbConfig.ruby, "-I", File.expand_path("../../lib", __dir__), "-e", script, @root
    )

    assert status.success?, stderr
    assert_equal output, stdout.dup.force_encoding(Encoding::UTF_8)
  end

  def test_rootless_writer_keeps_parent_creation_behavior
    output = File.join(@tmp, "rootless", "nested", "output.rb")

    HXRuby::Generators::Common.write_file(output, "class Rootless; end\n")

    assert_equal "class Rootless; end\n", File.read(output)
  end

  def test_manifest_owned_output_symlink_cannot_escape_root
    outside = write_outside("outside.rb", "before\n")
    output = symlink_output("generated/owned.rb", outside)
    write_manifest("generated/owned.rb")

    error = assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.write_file(output, "after\n", root: @root, kind: "ruby", source: "test")
    end

    assert_match(/must not be a symlink|resolves outside/, error.message)
    assert_equal "before\n", File.read(outside)
  end

  def test_force_does_not_bypass_output_symlink_containment
    outside = write_outside("forced.rb", "before\n")
    output = symlink_output("generated/forced.rb", outside)

    assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.write_file(output, "after\n", force: true, root: @root, kind: "ruby", source: "test")
    end

    assert_equal "before\n", File.read(outside)
  end

  def test_symlinked_parent_cannot_redirect_new_output
    outside_dir = File.join(@tmp, "outside")
    FileUtils.mkdir_p(outside_dir)
    File.symlink(outside_dir, File.join(@root, "generated"))
    output = File.join(@root, "generated", "new.rb")

    error = assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.write_file(output, "after\n", force: true, root: @root, kind: "ruby", source: "test")
    end

    assert_match(/resolves outside/, error.message)
    refute_path_exists File.join(outside_dir, "new.rb")
  end

  def test_manifest_symlink_cannot_redirect_manifest_write
    outside = write_outside("manifest.json", "outside manifest\n")
    FileUtils.mkdir_p(File.join(@root, ".railshx"))
    File.symlink(outside, File.join(@root, ".railshx", "manifest.json"))
    output = File.join(@root, "generated", "owned.rb")

    assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.write_file(
        output,
        "class Owned; end\n",
        root: @root,
        kind: "ruby",
        source: "test"
      )
    end

    assert_equal "outside manifest\n", File.read(outside)
    refute_path_exists output
  end

  def test_clean_validates_every_output_before_deleting
    safe_output = File.join(@root, "generated", "safe.rb")
    FileUtils.mkdir_p(File.dirname(safe_output))
    File.write(safe_output, "safe\n")
    outside = write_outside("outside-clean.rb", "outside\n")
    symlink_output("generated/linked.rb", outside)
    write_manifest("generated/safe.rb", "generated/linked.rb")

    assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.clean_owned_outputs(@root)
    end

    assert_equal "safe\n", File.read(safe_output)
    assert_equal "outside\n", File.read(outside)
  end

  def test_client_import_rewrite_rejects_symlink_output
    client_root = File.join(@root, "app", "javascript", "railshx")
    FileUtils.mkdir_p(client_root)
    outside = write_outside("outside.js", 'import value from "./value.js";\n')
    File.symlink(outside, File.join(client_root, "linked.js"))

    error = assert_raises(HXRuby::Generators::Error) do
      Dir.chdir(@root) do
        HXRuby::Tasks.rewrite_importmap_module_imports("app/javascript/railshx", "railshx")
      end
    end

    assert_match(/must not be a symlink|resolves outside/, error.message)
    assert_equal 'import value from "./value.js";\n', File.read(outside)
  end

  def test_doctor_provenance_summary_names_manifest_sources
    output = File.join(@root, "generated", "owned.rb")
    HXRuby::Generators::Common.write_file(
      output,
      "class Owned; end\n",
      root: @root,
      kind: "ruby",
      source: "hxruby:generator"
    )

    summary = Dir.chdir(@root) do
      HXRuby::Tasks.describe_manifest_provenance(".railshx/manifest.json")
    end

    assert_equal(
      'generated ownership manifest .railshx/manifest.json version 1 tracks 1 outputs; generator sources ["hxruby:generator"]',
      summary
    )
  end

  def test_doctor_rejects_unknown_manifest_version
    manifest_path = File.join(@root, ".railshx", "manifest.json")
    FileUtils.mkdir_p(File.dirname(manifest_path))
    File.write(manifest_path, JSON.pretty_generate({ "version" => 2, "outputs" => [] }) + "\n")

    errors, warnings = Dir.chdir(@root) do
      HXRuby::Tasks.diagnose_manifest_outputs(".railshx/manifest.json")
    end

    assert_empty warnings
    assert_equal 1, errors.length
    assert_match(/\AUnsupported RailsHx manifest version 2 in \.railshx\/manifest\.json; .*Restore the file from version control/, errors.first)
  end

  def test_doctor_warns_when_the_lockfile_pairs_json3_with_an_activesupport_that_cannot_decode
    write_lockfile("activesupport" => "8.1.3", "json" => "3.2.0")

    warning = Dir.chdir(@root) { HXRuby::Tasks.diagnose_json_rails_compatibility("Gemfile.lock") }

    assert_includes warning, "ActiveSupport 8.1.3 with json 3.2.0"
    assert_includes warning, "upgrade to Rails 8.1.4 or later"
  end

  def test_doctor_accepts_a_lockfile_with_a_fixed_activesupport_or_json2
    write_lockfile("activesupport" => "8.1.4.1", "json" => "3.2.0")
    assert_nil Dir.chdir(@root) { HXRuby::Tasks.diagnose_json_rails_compatibility("Gemfile.lock") }

    write_lockfile("activesupport" => "8.1.3", "json" => "2.21.2")
    assert_nil Dir.chdir(@root) { HXRuby::Tasks.diagnose_json_rails_compatibility("Gemfile.lock") }
  end

  # Without json in the lockfile the application loads the json default gem.
  def test_doctor_uses_the_loaded_json_when_the_lockfile_has_none
    write_lockfile("activesupport" => "7.2.3.1")

    warning = Dir.chdir(@root) { HXRuby::Tasks.diagnose_json_rails_compatibility("Gemfile.lock") }

    # Which branch runs depends on the json this Ruby loaded: json 3 warns.
    expected = HXRuby::SupportMatrix.json_activesupport_warning("7.2.3.1", JSON::VERSION)
    if expected
      assert_includes expected, "ActiveSupport 7.2.3.1 with json #{JSON::VERSION}"
      assert_equal expected, warning
    else
      assert_nil warning
    end
  end

  def test_doctor_finds_the_lockfile_through_bundler
    File.write(File.join(@root, "Gemfile"), "source \"https://rubygems.org\"\n")
    write_lockfile("activesupport" => "8.0.5.2", "json" => "3.2.0")
    previous = ENV.delete("BUNDLE_GEMFILE")

    warning = Dir.chdir(@root) { HXRuby::Tasks.diagnose_json_rails_compatibility }

    assert_includes warning, "ActiveSupport 8.0.5.2 with json 3.2.0"
    assert_includes warning, "no Rails 8.0 release fixes this yet"
  ensure
    ENV["BUNDLE_GEMFILE"] = previous if previous
  end

  def test_doctor_skips_a_missing_or_unreadable_lockfile
    assert_nil Dir.chdir(@root) { HXRuby::Tasks.diagnose_json_rails_compatibility("Gemfile.lock") }

    File.write(File.join(@root, "Gemfile.lock"), "<<<<<<< HEAD\nGEM\n=======\n>>>>>>> other\n")
    assert_nil Dir.chdir(@root) { HXRuby::Tasks.diagnose_json_rails_compatibility("Gemfile.lock") }
  end

  def test_atomic_route_extern_write_rejects_symlink_output
    outside = write_outside("routes.hx", "before\n")
    output = symlink_output("src_haxe/routes/Routes.hx", outside)

    assert_raises(HXRuby::Generators::Error) do
      Dir.chdir(@root) do
        HXRuby::Tasks.write_route_extern_atomically(output, "after\n")
      end
    end

    assert_equal "before\n", File.read(outside)
  end

  # The role is derived from the entry, so a manifest written by an earlier
  # release (the same fields, no role) is classified by the same rule.
  def test_manifest_role_is_derived_from_the_recorded_lane
    roles = {
      ["ruby_source", "reflaxe.ruby:compile"] => :output,
      ["rails_template", "@:railsTemplate views.TodoIndexView"] => :output,
      ["rails_migration", "@:railsMigration migrations.CreateTodos"] => :output,
      ["route_manifest", "@:railsRoutes routes.AppRoutes"] => :output,
      ["haxe_source", "hxruby:install"] => :scaffold,
      ["haxe_dependency", "hxruby:install"] => :scaffold,
      ["haxe_config", "hxruby:install"] => :scaffold,
      ["app_scaffold", "hxruby:install"] => :scaffold,
      ["docs", "hxruby:adopt"] => :scaffold,
      ["haxe_adopted_service", "hxruby:adopt"] => :scaffold,
      ["haxe_migration_source", "hxruby:scaffold"] => :scaffold,
      ["file", "hxruby:generator"] => :scaffold,
      ["route_extern", "hxruby:routes"] => :generated_source,
      ["ruby", "some-other-tool"] => :generated_source,
      ["file", nil] => :generated_source,
    }

    roles.each do |(kind, source), expected|
      entry = { "output" => "x", "kind" => kind, "source" => source, "sha256" => "0" * 64 }
      assert_equal expected, HXRuby::Generators::Common.manifest_role(entry), "#{kind} from #{source.inspect}"
    end
  end

  def test_clean_removes_compiler_output_and_keeps_scaffolds_and_generated_sources
    files = old_format_app
    edited = File.join(@root, "src_haxe", "client", "Boot.hx")
    File.write(edited, "// edited by the user\n")

    planned = HXRuby::Generators::Common.clean_owned_outputs(@root, dry_run: true)
    assert_equal ["app/controllers/home_controller.rb", "app/views/home/index.html.erb"], planned
    files.each_key { |relative| assert_path_exists File.join(@root, relative) }
    assert_equal files.length, HXRuby::Generators::Common.read_manifest(@root).fetch("outputs").length

    removed = HXRuby::Generators::Common.clean_owned_outputs(@root)

    assert_equal planned, removed
    removed.each { |relative| refute_path_exists File.join(@root, relative) }
    refute_path_exists File.join(@root, "app", "views")
    kept = files.keys - removed
    kept.each { |relative| assert_path_exists File.join(@root, relative) }
    assert_equal "// edited by the user\n", File.read(edited)
    assert_equal kept.sort, HXRuby::Generators::Common.read_manifest(@root).fetch("outputs").map { |entry| entry.fetch("output") }
  end

  # A transferred migration is compiler output, but databases may already
  # have run it: clean keeps the file and its manifest entry, and removes an
  # ordinary Haxe-authored migration as before (haxe_ruby-w7fn.2).
  def test_clean_keeps_a_transferred_migration
    transferred = "db/migrate/20260824000000_add_status_to_widgets.rb"
    ordinary = "db/migrate/20260101000000_create_todos.rb"
    files = old_format_app(
      transferred => ["rails_migration", "@:railsMigration migrations.AddStatusToWidgets"],
      "src_haxe/migrations/AddStatusToWidgets.hx" => ["haxe_migration_source", "hxruby:adopt"],
      ordinary => ["rails_migration", "@:railsMigration migrations.CreateTodos"],
      "src_haxe/migrations/CreateTodos.hx" => ["haxe_migration_source", "hxruby:migration"]
    )
    File.write(File.join(@root, "_GeneratedFiles.json"), JSON.generate("filesGenerated" => [transferred, ordinary]))
    transferred_bytes = File.binread(File.join(@root, transferred))

    planned = HXRuby::Generators::Common.clean_owned_outputs(@root, dry_run: true)
    removed = HXRuby::Generators::Common.clean_owned_outputs(@root)

    assert_equal planned, removed
    assert_includes removed, ordinary
    refute_includes removed, transferred
    refute_path_exists File.join(@root, ordinary)
    assert_equal transferred_bytes, File.binread(File.join(@root, transferred))
    outputs = HXRuby::Generators::Common.read_manifest(@root).fetch("outputs").map { |entry| entry.fetch("output") }
    assert_includes outputs, transferred
    refute_includes outputs, ordinary
    assert_equal [transferred], JSON.parse(File.read(File.join(@root, "_GeneratedFiles.json"))).fetch("filesGenerated")
    assert_equal files.length - removed.length, outputs.length
  end

  def test_edited_scaffold_still_needs_force_after_clean
    old_format_app
    build = File.join(@root, "build.hxml")
    File.write(build, "# edited by the user\n")
    HXRuby::Generators::Common.clean_owned_outputs(@root)

    error = assert_raises(HXRuby::Generators::Error) do
      HXRuby::Generators::Common.write_file(build, "# regenerated\n", root: @root, kind: "app_scaffold", source: "hxruby:install")
    end

    assert_match(/modified RailsHx output/, error.message)
    assert_equal "# edited by the user\n", File.read(build)
  end

  def test_check_accepts_edited_and_deleted_scaffolds
    old_format_app
    File.write(File.join(@root, "src_haxe", "client", "Boot.hx"), "// edited by the user\n")
    File.write(File.join(@root, "AGENTS.md"), "# edited by the user\n")
    FileUtils.rm_f(File.join(@root, "docs", "railshx", "hotwire.md"))

    notes = []
    errors, warnings = Dir.chdir(@root) do
      HXRuby::Tasks.diagnose_manifest_outputs(".railshx/manifest.json", notes: notes)
    end

    assert_empty errors
    assert_empty warnings
    assert_equal ["2 scaffolded file(s) edited and 1 removed since generation; they are user-owned, so this is not drift"], notes

    stdout, stderr = capture_io do
      Dir.chdir(@root) { HXRuby::Tasks.validate_generated_artifacts_for_check }
    end
    assert_match(/\[hxruby:check\] INFO: 2 scaffolded file\(s\) edited and 1 removed/, stdout)
    assert_empty stderr
  end

  def test_check_still_fails_on_edited_or_missing_generated_files
    old_format_app
    File.write(File.join(@root, "app", "controllers", "home_controller.rb"), "class HandEdited; end\n")
    FileUtils.rm_f(File.join(@root, "app", "views", "home", "index.html.erb"))
    File.write(File.join(@root, "src_haxe", "routes", "Routes.hx"), "// hand edited extern\n")

    errors, warnings = Dir.chdir(@root) do
      HXRuby::Tasks.diagnose_manifest_outputs(".railshx/manifest.json")
    end

    assert_empty errors
    assert_equal 3, warnings.length
    assert_match(/checksum drifted: app\/controllers\/home_controller\.rb/, warnings.join("\n"))
    assert_match(/is missing: app\/views\/home\/index\.html\.erb/, warnings.join("\n"))
    assert_match(/checksum drifted: src_haxe\/routes\/Routes\.hx/, warnings.join("\n"))

    _stdout, stderr = capture_io do
      assert_raises(SystemExit) do
        Dir.chdir(@root) { HXRuby::Tasks.validate_generated_artifacts_for_check }
      end
    end
    assert_match(/\[hxruby:check\] ERROR: manifest output checksum drifted: app\/controllers\/home_controller\.rb/, stderr)
    assert_match(/generated artifact validation failed/, stderr)
  end

  private

  # The errors, warnings, harmless problems and notes for this manifest text.
  def diagnose(text)
    FileUtils.mkdir_p(File.join(@root, ".railshx"))
    File.binwrite(File.join(@root, ".railshx", "manifest.json"), text)
    harmless = []
    notes = []
    errors, warnings = Dir.chdir(@root) { HXRuby::Tasks.diagnose_manifest_outputs(".railshx/manifest.json", notes: notes, harmless: harmless) }
    [errors, warnings, harmless, notes]
  end

  def provenance
    Dir.chdir(@root) { HXRuby::Tasks.describe_manifest_provenance(".railshx/manifest.json").to_s }
  end

  # A manifest in the exact shape that earlier releases wrote: generator,
  # route-task and compiler entries with `output`, `kind`, `source`, `sha256`.
  def old_format_app(extra = {})
    files = {
      "build.hxml" => ["app_scaffold", "hxruby:install"],
      ".haxerc" => ["haxe_config", "hxruby:install"],
      "AGENTS.md" => ["app_scaffold", "hxruby:install"],
      "CLAUDE.md" => ["app_scaffold", "hxruby:install"],
      "haxe_libraries/genes.hxml" => ["haxe_dependency", "hxruby:install"],
      "docs/railshx/hotwire.md" => ["docs", "hxruby:install"],
      "src_haxe/client/Boot.hx" => ["haxe_source", "hxruby:install"],
      "src_haxe/models/Todo.hx" => ["haxe_source", "hxruby:scaffold"],
      "src_haxe/adopted/BillingService.hx" => ["haxe_adopted_service", "hxruby:adopt"],
      "src_haxe/routes/Routes.hx" => ["route_extern", "hxruby:routes"],
      "app/controllers/home_controller.rb" => ["ruby_source", "reflaxe.ruby:compile"],
      "app/views/home/index.html.erb" => ["rails_template", "@:railsTemplate views.HomeIndexView"],
    }.merge(extra)
    entries = files.map do |relative, (kind, source)|
      path = File.join(@root, relative)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "original #{relative}\n")
      { "output" => relative, "kind" => kind, "source" => source, "sha256" => Digest::SHA256.file(path).hexdigest }
    end
    manifest_path = File.join(@root, ".railshx", "manifest.json")
    FileUtils.mkdir_p(File.dirname(manifest_path))
    File.write(manifest_path, JSON.pretty_generate({ "version" => 1, "outputs" => entries.sort_by { |entry| entry.fetch("output") } }) + "\n")
    files
  end

  def write_outside(name, content)
    path = File.join(@tmp, name)
    File.write(path, content)
    path
  end

  # A Bundler lockfile that pins the given gems, in the shape Bundler writes.
  def write_lockfile(versions)
    specs = versions.map { |name, version| "    #{name} (#{version})\n" }.join
    dependencies = versions.keys.map { |name| "  #{name}\n" }.join
    File.write(
      File.join(@root, "Gemfile.lock"),
      "GEM\n  remote: https://rubygems.org/\n  specs:\n#{specs}\nPLATFORMS\n  ruby\n\nDEPENDENCIES\n#{dependencies}"
    )
  end

  def symlink_output(relative, target)
    output = File.join(@root, relative)
    FileUtils.mkdir_p(File.dirname(output))
    File.symlink(target, output)
    output
  end

  def write_manifest(*outputs)
    manifest_path = File.join(@root, ".railshx", "manifest.json")
    FileUtils.mkdir_p(File.dirname(manifest_path))
    entries = outputs.map do |output|
      output_path = File.join(@root, output)
      sha256 = File.file?(output_path) ? Digest::SHA256.file(output_path).hexdigest : Digest::SHA256.hexdigest("")
      { "output" => output, "kind" => "ruby", "source" => "test", "sha256" => sha256 }
    end
    File.write(manifest_path, JSON.pretty_generate({ "version" => 1, "outputs" => entries }) + "\n")
  end

  # A contract case gives the file as raw `text` or as the JSON value `manifest`.
  def manifest_contract_text(item)
    return [item.fetch("bytesHex")].pack("H*") if item.key?("bytesHex")

    item.key?("text") ? item.fetch("text") : JSON.generate(item.fetch("manifest"))
  end
end
