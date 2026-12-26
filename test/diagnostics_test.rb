# frozen_string_literal: true

# Unit test for the machine-readable diagnostics of the Rake tasks
# (`npm run test:diagnostics`): the Haxe output parser, the code table, hint
# attachment, and the `FORMAT=json` document.
#
# The compiler texts below are copies of real Haxe 4.3.7 output in the default,
# `indent` and `pretty` report formats. The Rake task tests run
# `rake hxruby:* FORMAT=json` in a child process with a fake `haxe` command, so
# the test needs no Haxe installation. `npm run test:check-json-diagnostics`
# runs the same tasks against the real compiler.

require "digest"
require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"
require "hxruby/diagnostics"
require "hxruby/generators/translations"
require_relative "support/json_schema_subset"

class DiagnosticsTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  SCHEMA = JSON.parse(File.read(File.join(ROOT, "docs/hxruby-diagnostics.schema.json")))
  Parser = HXRuby::Diagnostics::Parser

  def setup
    @root = Dir.mktmpdir("hxruby-diagnostics.")
  end

  def teardown
    FileUtils.remove_entry(@root) if File.exist?(@root)
  end

  # ---- Haxe output: default format ---------------------------------------

  def test_default_format_gives_file_line_and_range
    found = parse("Main.hx:7: characters 3-21 : String should be Int\nMain.hx:8: characters 8-12 : Class<Main> has no field nope\n")

    assert_equal(2, found.length)
    assert_equal(
      {
        "severity" => "error", "source" => "haxe", "code" => nil, "file" => "Main.hx", "line" => 7, "column" => 3,
        "endLine" => 7, "endColumn" => 21, "message" => "String should be Int", "hint" => nil
      },
      found.first
    )
    assert_equal([8, 8, 12], found.last.values_at("line", "column", "endColumn"))
  end

  def test_default_format_joins_the_following_lines_of_one_message
    found = parse(<<~TEXT)
      Main.hx:6: characters 5-17 : Object requires field y
      Main.hx:6: characters 5-17 : ... For function argument 'a'
      Main.hx:7: characters 3-21 : String should be Int
    TEXT

    assert_equal(["Object requires field y\nFor function argument 'a'", "String should be Int"], found.map { |entry| entry["message"] })
  end

  def test_indent_format_joins_the_indented_lines
    found = parse("Main.hx:6: characters 5-17 : Object requires field y\n  Main.hx:6: characters 5-17 : For function argument 'a'\n")

    assert_equal(["Object requires field y\nFor function argument 'a'"], found.map { |entry| entry["message"] })
  end

  def test_line_range_and_single_character
    found = parse("src/W.hx:9: lines 9-11 : () -> Int should be Int\nsrc/W.hx:4: character 7 : Unexpected }\n")

    assert_equal([9, nil, 11, nil], found.first.values_at("line", "column", "endLine", "endColumn"))
    assert_equal([4, 7, 4, 7], found.last.values_at("line", "column", "endLine", "endColumn"))
  end

  def test_warning_severity
    found = parse("src/A.hx:4: characters 3-6 : Warning : (WDeprecated) This function is deprecated\n", failed: false)

    assert_equal(["warning"], found.map { |entry| entry["severity"] })
    assert_equal("(WDeprecated) This function is deprecated", found.first["message"])
  end

  def test_code_tag_becomes_the_code_and_leaves_the_message
    found = parse("src_haxe/routes/AppRoutes.hx:3: characters 1-9 : [RHX2001] @:railsRoutes requires -D reflaxe_ruby_rails. Add the line.\n")

    assert_equal("RHX2001", found.first["code"])
    assert_equal("@:railsRoutes requires -D reflaxe_ruby_rails. Add the line.", found.first["message"])
  end

  def test_an_unknown_tag_stays_in_the_message
    found = parse("src/A.hx:3: characters 1-9 : [RHX9999] not in the table\n")

    assert_nil(found.first["code"])
    assert_equal("[RHX9999] not in the table", found.first["message"])
  end

  def test_a_failed_build_without_a_position_gives_one_error
    found = parse("Type not found : Nope\n")

    assert_equal(1, found.length)
    assert_equal(["error", nil, nil, "Type not found : Nope"], found.first.values_at("severity", "file", "line", "message"))
  end

  def test_a_passing_build_ignores_text_without_a_position
    assert_empty(parse("some note on the error stream\n", failed: false))
  end

  # ---- Haxe output: pretty format ----------------------------------------

  PRETTY = <<~TEXT
    [ERROR] src/Main.hx:6: characters 5-17

     6 |   f({x: 1, z: 2});
       |     ^^^^^^^^^^^^
       | Object requires field y
       | For function argument 'a'

    [ERROR] src/W.hx:9: lines 9-11

      9 |   var f:Int = function() {
     10 |    return 1;
     11 |   };
        |
        | [RHX2003] Rails form field helpers must be used inside <form_with> or H.formWith(...).

    [WARNING] src/A.hx:4: characters 3-6

     4 |   old();
       |   ^^^
       | (WDeprecated) This function is deprecated

  TEXT

  def test_pretty_format
    found = parse(PRETTY)

    assert_equal(%w[error error warning], found.map { |entry| entry["severity"] })
    assert_equal(["src/Main.hx", 6, 5, 6, 17], found[0].values_at("file", "line", "column", "endLine", "endColumn"))
    assert_equal("Object requires field y\nFor function argument 'a'", found[0]["message"])
    assert_equal(["src/W.hx", 9, nil, 11, nil, "RHX2003"], found[1].values_at("file", "line", "column", "endLine", "endColumn", "code"))
    assert_equal("Rails form field helpers must be used inside <form_with> or H.formWith(...).", found[1]["message"])
    assert_equal("(WDeprecated) This function is deprecated", found[2]["message"])
  end

  def test_error_without_a_position_in_both_formats
    classic = parse("src/Main.hx:1: lines 1-5 : [RHX2020] RailsHx refuses to overwrite non-owned Rails artifact a.rb.\n" \
      "[RHX2021] RailsHx output ownership check failed for 1 file(s); no output was written.\nother text\n")
    pretty = parse(<<~TEXT)
      [ERROR] src/Main.hx:1: lines 1-5

       1 | class Main {
       - |   [...]
       5 | }
         |
         | [RHX2020] RailsHx refuses to overwrite non-owned Rails artifact a.rb.

      [ERROR] (unknown position)

         | [RHX2021] RailsHx output ownership check failed for 1 file(s); no output was written.

    TEXT

    assert_equal(classic, pretty)
    assert_equal(%w[RHX2020 RHX2021], classic.map { |entry| entry["code"] })
    assert_equal([nil, nil, nil, nil, nil], classic.last.values_at("file", "line", "column", "endLine", "endColumn"))
    assert_equal("RailsHx output ownership check failed for 1 file(s); no output was written.", classic.last["message"])
  end

  def test_pretty_format_with_colours
    text = "\e[30;41m ERROR \e[0m Main.hx:8: characters 8-12\n\n 8 | \e[2m  Main.\e[0m\e[1mnope\e[0m\e[2m();\e[0m\n" \
      "   |        \e[31m^^^^\e[0m\n   | Class<Main> has no field nope\n\n"
    found = parse(text)

    assert_equal([["Main.hx", 8, 8, 12, "Class<Main> has no field nope"]], found.map { |entry| entry.values_at("file", "line", "column", "endColumn", "message") })
  end

  # ---- hints --------------------------------------------------------------

  def test_hint_and_its_code_attach_to_their_error
    found = parse(<<~TEXT)
      src_haxe/views/TodoListView.hx:9: characters 36-47 : Class<routes.Routes> has no field missingPath
      src_haxe/views/TodoListView.hx:12: characters 3-9 : String should be Int
      src_haxe/controllers/TodosController.hx:30: characters 5-40 : Object requires field todos
      src_haxe/controllers/TodosController.hx:30: characters 5-40 : ... For function argument 'locals'
    TEXT

    assert_equal(["RHX3001", nil, "RHX3004"], found.map { |entry| entry["code"] })
    assert_match(/\A`missingPath` is not a route helper\./, found[0]["hint"])
    assert_includes(found[0]["hint"], "bundle exec rake hxruby:gen:routes")
    assert_nil(found[1]["hint"])
    assert_match(/\AThe render does not pass the template local `todos`\./, found[2]["hint"])
  end

  # `npm run test:docs-diagnostics` proves that the compiler prints the messages
  # on the page. This test proves that each message gets the hint code under
  # which the page lists it.
  def test_the_examples_page_lists_each_message_under_its_hint_code
    page = File.read(File.join(ROOT, "docs/diagnostic-examples.md"))
    sections = page.scan(/^### (RHX3\d{3}): .*?\n(.*?)(?=^\#{2,3} )/m)

    assert_equal(HXRuby::DiagnosticCodes.all.map(&:code).grep(/\ARHX3/), sections.map(&:first))
    # The hints for a text read the generated file with the texts.
    write("config/locales/en.yml", File.read(File.join(ROOT, "test/fixtures/rails_translations/config/locales/en.yml")))
    capture_io { HXRuby::Generators::Translations.run(["--root", @root, "--output", "src_haxe/i18n/Texts.hx"]) }
    sections.each do |code, body|
      sources = body.scan(/^The mistake, in .*?```haxe\n(.*?)```/m).flatten
      messages = body.scan(/^The message:\n\n```text\n(.*?)```/m).flatten
      refute_empty(messages)
      messages.zip(sources).each do |message, source|
        # The page has no positions, so the example becomes one line of a file.
        write("Example.hx", source.lines.map(&:strip).join(" "))
        # Haxe prints these in a list of overloads, which the page leaves out.
        message = "Overload resolution failed for rails.active_record.Relation\n#{message}" if %w[RHX3006 RHX3010].include?(code)
        output = message.lines.map { |line| "Example.hx:1: characters 1-2 : #{line}" }.join
        assert_equal([code], parse(output).filter_map { |entry| entry["code"] }, message)
      end
    end
  end

  # Haxe prints one column typo in `where` as many errors. The document has one
  # diagnostic: the position and the text of the cause, and then all other
  # lines of the report.
  def test_an_overload_report_with_a_known_cause_is_one_diagnostic
    report = <<~TEXT
      src_haxe/A.hx:3: characters 10-34 : Could not find a suitable overload, reasons follow
      src_haxe/A.hx:3: characters 10-34 : Overload resolution failed for (attrs : { ?title : Null<String> }) -> rails.active_record.Relation<models.Todo>
      src_haxe/A.hx:3: characters 22-27 : { titel : String } has extra field titel
      src_haxe/A.hx:3: characters 22-27 : ... For function argument 'attrs'
      src_haxe/A.hx:3: characters 10-34 : Overload resolution failed for (predicate : rails.active_record.Predicate<models.Todo>) -> rails.active_record.Relation<models.Todo>
      src_haxe/A.hx:3: characters 21-33 : { titel : String } should be rails.active_record.Predicate<models.Todo>
      src_haxe/A.hx:3: characters 21-33 : ... For function argument 'predicate'
      src_haxe/A.hx:3: characters 10-34 : End of overload failure reasons
    TEXT
    before = "src_haxe/A.hx:2: characters 1-2 : String should be Int\n"
    after = "src_haxe/A.hx:4: characters 1-2 : Unknown identifier : x\n"

    found = parse(before + report + after)

    assert_equal([[nil, 2], ["RHX3006", 3], [nil, 4]], found.map { |entry| entry.values_at("code", "line") })
    typo = found[1]
    assert_equal([22, 27], typo.values_at("column", "endColumn"))
    assert_match(/\A\{ titel : String \} has extra field titel\nFor function argument 'attrs'\n/, typo["message"])
    assert_match(/\A`titel` is not a model column\. Did you mean `title`\?/, typo["hint"])
    report.lines.each { |line| assert_includes(typo["message"], line.chomp.sub(/\A.*?characters \d+-\d+ : (?:\.\.\. )?/, "")) }
  end

  def test_an_overload_report_without_a_known_cause_stays_as_haxe_wrote_it
    found = parse(<<~TEXT)
      src_haxe/A.hx:3: characters 10-34 : Could not find a suitable overload, reasons follow
      src_haxe/A.hx:3: characters 10-34 : Overload resolution failed for (value : Int) -> Void
      src_haxe/A.hx:3: characters 22-27 : String should be Int
      src_haxe/A.hx:3: characters 22-27 : ... For function argument 'value'
      src_haxe/A.hx:3: characters 10-34 : End of overload failure reasons
    TEXT

    assert_equal(4, found.length)
    assert_equal([nil], found.map { |entry| entry["code"] }.uniq)
  end

  # The two guides show one build as text and as a JSON document.
  def test_the_documents_in_the_guides_are_what_the_parser_gives
    guide = File.read(File.join(ROOT, "docs/agent-workflow.md"))
    compiler, hint = guide[/^```text\n(src_haxe.*?)```/m, 1].lines(chomp: true)

    [guide, File.read(File.join(ROOT, "docs/diagnostic-codes.md"))].each do |text|
      shown = JSON.parse(text[/^```json\n(\{\n  "schemaVersion".*?)```/m, 1])
      assert_empty(JsonSchemaSubset.errors(SCHEMA, shown))
      assert_equal(parse(compiler), shown.fetch("diagnostics"))
    end
    assert_equal("[hxruby] #{HXRuby::DiagnosticHints.messages(compiler).fetch(0)}", hint)
  end

  def test_hint_attaches_in_the_pretty_format
    found = parse(<<~TEXT)
      [ERROR] src_haxe/views/TodoListView.hx:9: characters 36-47

       9 |   Routes.missingPath()
         |          ^^^^^^^^^^^
         | Class<routes.Routes> has no field missingPath

    TEXT

    assert_equal(["RHX3001"], found.map { |entry| entry["code"] })
    assert_match(/is not a route helper/, found.first["hint"])
  end

  # ---- code table ---------------------------------------------------------

  def test_every_code_is_unique_and_well_formed
    codes = HXRuby::DiagnosticCodes.all

    assert_operator(codes.length, :>=, 30)
    assert_equal(codes.map(&:code).uniq, codes.map(&:code))
    assert_equal(codes.map(&:name).uniq, codes.map(&:name))
    codes.each { |entry| assert_match(HXRuby::DiagnosticCodes::FORMAT, entry.code) }
  end

  # Each text is the message that the library writes today.
  TASK_MESSAGES = {
    "manifest output checksum drifted: app/models/todo.rb (this compiled file was edited outside RailsHx, and a compile replaces it)" => ["RHX1001", "app/models/todo.rb"],
    "manifest output checksum drifted: app/models/todo.rb (this compiled file was edited outside RailsHx: move the change into the Haxe source and run bundle exec rake hxruby:compile)" => ["RHX1001", "app/models/todo.rb"],
    "manifest output checksum drifted: src_haxe/routes/Routes.hx (run its generator again with --force, or FORCE=1 for a Rake task, to replace it; or remove its manifest entry and generated header to keep the edit under Rails ownership)" => ["RHX1002", "src_haxe/routes/Routes.hx"],
    "manifest output is missing: app/models/todo.rb (run bundle exec rake hxruby:compile or hxruby:clean)" => ["RHX1003", "app/models/todo.rb"],
    "Unsupported RailsHx manifest version 9 in .railshx/manifest.json; this hxruby supports version 1. Restore the file from version control, or correct it by hand." => ["RHX1004", nil],
    "Invalid RailsHx manifest .railshx/manifest.json: duplicate output \"app/a.rb\". The compiler and the generators refuse this manifest." => ["RHX1004", nil],
    "invalid JSON in .railshx/routes.haxe.json: unexpected token" => ["RHX1004", nil],
    "Refusing to overwrite non-RailsHx-owned file /app/src_haxe/routes/Routes.hx. Re-run with FORCE=1 only if you intend to take ownership." => ["RHX1010", "/app/src_haxe/routes/Routes.hx"],
    "Refusing to overwrite non-RailsHx-owned file /app/config/routes.rb." => ["RHX1010", "/app/config/routes.rb"],
    "Refusing to overwrite modified RailsHx output /app/a.rb. Re-run with --force (FORCE=1 for a Rake task) to replace it, or remove its manifest entry and generated header to take Rails ownership." => ["RHX1011", "/app/a.rb"],
    "Refusing to clean modified RailsHx output app/a.rb. Restore its recorded content, or remove its manifest entry and generated header to keep it under Rails ownership." => ["RHX1011", "app/a.rb"],
    "Refusing to generate migration because db/migrate/20260101000000_create_todos.rb already exists and is not RailsHx-owned." => ["RHX1012", "db/migrate/20260101000000_create_todos.rb"],
    "The Haxe library genes is not installed. Run: haxelib install genes" => ["RHX1020", nil],
    "The lix `haxe` command reads haxe_libraries/genes.hxml for the library genes, and that file is missing. Run: lix install haxelib:genes" => ["RHX1020", nil],
    "haxe_libraries/reflaxe.ruby.hxml points at .haxelib/reflaxe.ruby, and that directory does not exist." => ["RHX1020", nil],
    "Status 244 is from the lix `haxe` command. It stopped before the compiler started. Check .haxerc and the files in haxe_libraries/, then run `lix download`." => ["RHX1021", nil],
    "haxe is not on PATH." => ["RHX1022", nil],
    "haxe executable is not available on PATH" => ["RHX1022", nil],
    "server Haxe build file is missing: build.hxml" => ["RHX1023", "build.hxml"],
    "node executable is not available on PATH" => [nil, nil]
  }.freeze

  def test_task_messages_get_their_code_and_file
    TASK_MESSAGES.each do |message, (code, file)|
      found = HXRuby::Diagnostics.task_diagnostic(message)

      assert_equal([code, file, "hxruby", message], found.values_at("code", "file", "source", "message"), message)
    end
  end

  # The messages above must be the ones the library still writes.
  def test_task_message_samples_match_the_library_source
    source = %w[tasks.rb haxe_libraries.rb generators/common.rb generators/migration.rb].map { |name| File.read(File.join(ROOT, "lib/hxruby", name)) }.join
    [
      "manifest output checksum drifted: ", "(this compiled file was edited outside RailsHx", "(run its generator again with --force",
      "Invalid RailsHx manifest ", "Unsupported RailsHx manifest version ", "The compiler and the generators refuse this manifest.",
      "manifest output is missing: ", "Refusing to overwrite non-RailsHx-owned file ", "Refusing to overwrite modified RailsHx output ",
      "Refusing to clean modified RailsHx output ", "Refusing to generate migration because ", " is not installed. Run: haxelib install ",
      "and that file is missing. Run: ", ", and that directory does not exist.", " is from the lix `haxe` command.", " is not on PATH.",
      "haxe executable is not available on PATH", "server Haxe build file is missing: "
    ].each { |text| assert_includes(source, text) }
  end

  # ---- document -----------------------------------------------------------

  def test_document_matches_the_schema
    report = HXRuby::Diagnostics::Report.new(task: "hxruby:check", root: @root)
    report.add_compiler_output(PRETTY, failed: true)
    report.add_message("manifest output is missing: app/models/todo.rb (run bundle exec rake hxruby:compile or hxruby:clean)")
    report.add_message("3 scaffolded file(s) edited", severity: "info")
    document = JSON.parse(report.to_json(ok: false))

    assert_empty(JsonSchemaSubset.errors(SCHEMA, document))
    assert_equal([1, "hxruby", "hxruby:check", false], document.values_at("schemaVersion", "tool", "task", "ok"))
    assert_equal(5, document["diagnostics"].length)
    refute_includes(report.to_json(ok: false), "\n")
  end

  def test_schema_rejects_a_wrong_document
    document = { "schemaVersion" => 2, "tool" => "hxruby", "task" => "hxruby:check", "ok" => "no", "diagnostics" => [{ "severity" => "fatal" }] }

    problems = JsonSchemaSubset.errors(SCHEMA, document)

    assert_includes(problems, "$.schemaVersion: expected 1")
    assert_includes(problems, "$.ok: expected type boolean")
    assert_includes(problems, "$.diagnostics[0]: missing code")
  end

  # ---- Rake tasks ---------------------------------------------------------

  FAILING_HAXE = <<~SH
    #!/bin/sh
    echo "note on standard output"
    echo "src_haxe/views/TodoView.hx:4: characters 36-47 : Class<routes.Routes> has no field missingPath" >&2
    echo "src_haxe/Main.hx:2: characters 1-9 : [RHX2001] @:railsRoutes requires -D reflaxe_ruby_rails. Add the line." >&2
    exit 1
  SH

  PASSING_HAXE = <<~SH
    #!/bin/sh
    mkdir -p out
    echo "puts 1" > out/main.rb
    echo "src_haxe/Main.hx:2: characters 1-9 : Warning : (WDeprecated) old" >&2
  SH

  def test_check_json_reports_a_failed_build
    status, out, err = rake("hxruby:check", FAILING_HAXE)
    document = document(out)

    assert_equal(1, status)
    assert_equal(false, document["ok"])
    assert_equal(%w[RHX3001 RHX2001], document["diagnostics"].map { |entry| entry["code"] })
    assert_equal(["src_haxe/views/TodoView.hx", 4, 36, 47], document["diagnostics"].first.values_at("file", "line", "column", "endColumn"))
    assert_includes(document["diagnostics"].first["hint"], "bundle exec rake hxruby:gen:routes")
    # A person still sees the compiler text and the hint, on the error stream.
    assert_includes(err, "Class<routes.Routes> has no field missingPath")
    assert_includes(err, "[hxruby] hint: ")
    assert_includes(err, "note on standard output")
    refute_includes(err, "rake aborted!")
  end

  def test_check_json_reports_a_passing_build
    status, out, err = rake("hxruby:check", PASSING_HAXE)
    document = document(out)

    assert_equal(0, status, err)
    assert_equal(true, document["ok"])
    assert_equal([%w[warning src_haxe/Main.hx]], document["diagnostics"].map { |entry| entry.values_at("severity", "file") })
    assert_includes(err, "[hxruby:check] OK")
  end

  def test_check_json_reports_an_edited_compiled_file
    write("app/models/todo.rb", "edited\n")
    write(".railshx/manifest.json", JSON.generate(
      "version" => 1,
      "outputs" => [{ "output" => "app/models/todo.rb", "sha256" => Digest::SHA256.hexdigest("generated\n"), "kind" => "ruby", "source" => "reflaxe.ruby:compile" }]
    ))
    status, out, = rake("hxruby:check", PASSING_HAXE)
    document = document(out)

    assert_equal(1, status)
    assert_equal([["error", "RHX1001", "app/models/todo.rb", "hxruby"]], document["diagnostics"].map { |entry| entry.values_at("severity", "code", "file", "source") })
  end

  def test_check_json_reports_a_generated_ruby_syntax_error
    haxe = "#!/bin/sh\nmkdir -p out\nprintf 'def broken(\\n' > out/broken.rb\n"
    status, out, = rake("hxruby:check", haxe)
    found = document(out)["diagnostics"]

    assert_equal(1, status)
    assert_equal([["RHX1030", "out/broken.rb"]], found.map { |entry| entry.values_at("code", "file") })
    assert_kind_of(Integer, found.first["line"])
  end

  # One process checks all files, so the output has no line for each of them.
  def test_check_runs_no_code_and_prints_one_line_for_all_files
    haxe = "#!/bin/sh\nmkdir -p out\nprintf 'raise \"it ran\"\n' > out/one.rb\nprintf 'puts 1\n' > 'out/two words.rb'\n"
    status, out, err = rake("hxruby:check", haxe, format: "text")
    assert_equal [0, 1], [status, out.lines.grep(/ruby -c/).length], out + err
    assert_includes out, "ruby -c checked 2 generated Ruby files"
    refute_includes out + err, "Syntax OK"
  end

  # Before, the doctor said OK and the next compile failed.
  def test_doctor_names_a_missing_haxe_library
    hxml = "-lib no.such.library\n-D ruby_output=out\n-main Main\n"
    status, _out, err = rake("hxruby:doctor", PASSING_HAXE, format: "text", hxml: hxml)
    assert_equal 1, status
    assert_match(/ERROR: .*no\.such\.library/, err)
  end

  def test_a_generator_task_prints_its_files
    status, out, err = rake("hxruby:gen:template", PASSING_HAXE, format: "text", arguments: ["PATH=posts/row"])
    assert_equal 0, status, err
    assert_includes out, "create  src_haxe/views/posts/RowView.hx"
  end

  def test_compile_json_and_text_format
    status, out, = rake("hxruby:compile", FAILING_HAXE)
    assert_equal([1, "hxruby:compile", false], [status, *document(out).values_at("task", "ok")])

    status, out, err = rake("hxruby:compile", FAILING_HAXE, format: nil)
    assert_equal(1, status)
    assert_equal("note on standard output\n", out)
    assert_includes(err, "rake aborted!")
  end

  def test_doctor_json
    status, out, = rake("hxruby:doctor", PASSING_HAXE, hxml: nil)
    found = document(out)

    assert_equal([1, "hxruby:doctor", false], [status, *found.values_at("task", "ok")])
    assert_includes(found["diagnostics"].map { |entry| entry.values_at("severity", "code", "file") }, ["error", "RHX1023", "build.hxml"])
    assert_includes(found["diagnostics"].map { |entry| entry["severity"] }, "info")
  end

  # A lockfile pairing json 3 with ActiveSupport 8.1.3 gives a warning, never
  # an error. (The doctor fails here for the missing build file.)
  def test_doctor_warns_about_a_json3_lockfile_rails_cannot_decode
    write("Gemfile", "source \"https://rubygems.org\"\n")
    write("Gemfile.lock", "GEM\n  remote: https://rubygems.org/\n  specs:\n    activesupport (8.1.3)\n    json (3.2.0)\n\nPLATFORMS\n  ruby\n\nDEPENDENCIES\n  activesupport\n  json\n")
    status, out, = rake("hxruby:doctor", PASSING_HAXE, hxml: nil, env: { "BUNDLE_GEMFILE" => File.join(@root, "Gemfile") })
    found = document(out)

    assert_equal(1, status)
    warning = found["diagnostics"].find { |entry| entry["message"].to_s.include?("ActiveSupport 8.1.3 with json 3.2.0") }
    refute_nil(warning, out)
    assert_equal("warning", warning["severity"])
    assert_includes(warning["message"], "upgrade to Rails 8.1.4 or later")
    refute(found["diagnostics"].any? { |entry| entry["severity"] == "error" && entry["message"].to_s.include?("json 3") })
  end

  def test_unknown_format_is_refused
    status, out, err = rake("hxruby:check", PASSING_HAXE, format: "xml")

    assert_equal(1, status)
    assert_empty(out)
    assert_includes(err, "FORMAT must be text or json")
  end

  private

  def parse(output, failed: true)
    Parser.parse(output, failed: failed, root: @root)
  end

  def write(relative, content)
    path = File.join(@root, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end

  # Standard output of a JSON task must be the document and nothing else.
  def document(out)
    assert_equal(1, out.lines.length, "expected one line of JSON on standard output, got: #{out.inspect}")
    parsed = JSON.parse(out)
    assert_empty(JsonSchemaSubset.errors(SCHEMA, parsed))
    parsed
  end

  # Runs a Rake task in the app directory with `haxe` replaced by `script`.
  def rake(task, script, format: "json", hxml: "-D ruby_output=out\n-cp src_haxe\n-main Main\n", env: {}, arguments: [])
    write("bin/haxe", script)
    FileUtils.chmod(0o755, File.join(@root, "bin/haxe"))
    write("Rakefile", "require \"hxruby/tasks\"\n")
    write("build.hxml", hxml) if hxml
    env = { "PATH" => "#{File.join(@root, 'bin')}#{File::PATH_SEPARATOR}#{ENV.fetch('PATH')}", "FORMAT" => format }.merge(env)
    out, err, status = Open3.capture3(env, RbConfig.ruby, "-I", File.join(ROOT, "lib"), "-S", "rake", task, *arguments, chdir: @root)
    [status.exitstatus, out, err]
  end
end
