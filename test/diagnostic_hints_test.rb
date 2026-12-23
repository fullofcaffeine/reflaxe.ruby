# frozen_string_literal: true

# Unit test for the Rails-level hints that the Rake tasks add after a failed
# `haxe` run (`npm run test:diagnostic-hints`). The compiler messages below
# are copies of real Haxe 4.3.7 output for the todoapp example. The last tests
# run the Rake task helper with a fake `haxe` command, so the test needs no
# Haxe installation. `npm run test:todoapp-rails` proves the same shapes
# against the real compiler.

require "fileutils"
require "minitest/autorun"
require "tmpdir"
require "hxruby/diagnostic_hints"
require "hxruby/tasks"

class DiagnosticHintsTest < Minitest::Test
  ROUTES_COMMAND = "bundle exec rake hxruby:gen:routes"

  def setup
    @root = Dir.mktmpdir("hxruby-diagnostic-hints.")
    write("src_haxe/views/TodoView.hx", <<~HAXE)
      package views;
      class TodoView {
      	static function render() {
      		return H.linkTo("Home", Routes.rootPath({id: 1}), []);
      		return plain(1, 2);
      	}
      }
    HAXE
  end

  def teardown
    FileUtils.remove_entry(@root) if File.exist?(@root)
  end

  def test_missing_route_helper_names_the_route_extern_command
    hint = only_hint("src_haxe/views/TodoView.hx:4: characters 36-47 : Class<routes.Routes> has no field missingPath")

    assert_match(/\Asrc_haxe\/views\/TodoView\.hx:4: `missingPath` is not a route helper\./, hint)
    assert_includes(hint, ROUTES_COMMAND)
  end

  def test_missing_route_helper_with_a_suggestion_and_another_package
    hint = only_hint("src_haxe/A.hx:12: characters 18-26 : Class<app.routes.Routes> has no field todoPath (Suggestion: todosPath)")

    assert_includes(hint, "`todoPath` is not a route helper.")
  end

  def test_missing_route_param_names_the_param
    hint = only_hint("src_haxe/A.hx:13: characters 11-36 : Not enough arguments, expected id:rails.routing.RouteParam")

    assert_includes(hint, "needs a value for its `id` path param")
  end

  def test_too_many_arguments_gets_a_hint_only_for_a_route_helper_call
    hint = only_hint("src_haxe/views/TodoView.hx:4: characters 45-52 : Too many arguments")

    assert_includes(hint, "The route helper takes one value for each `:param` of its path")
    assert_includes(hint, ROUTES_COMMAND)
    assert_empty(hints("src_haxe/views/TodoView.hx:5: characters 10-20 : Too many arguments"))
    assert_empty(hints("src_haxe/views/Missing.hx:4: characters 45-52 : Too many arguments"))
  end

  def test_missing_template_locals
    one = only_hint(<<~OUTPUT)
      src_haxe/A.hx:17: characters 51-53 : Object requires field todos
      src_haxe/A.hx:17: characters 51-53 : ... For function argument 'locals'
    OUTPUT
    many = only_hint(<<~OUTPUT)
      src_haxe/A.hx:17: characters 51-53 : Object requires fields: todos, title
      src_haxe/A.hx:17: characters 51-53 : ... For function argument 'locals'
    OUTPUT

    assert_includes(one, "does not pass the template local `todos`. Add it to the locals object.")
    assert_includes(many, "does not pass the template locals `todos`, `title`. Add them to the locals object.")
  end

  def test_missing_fields_of_another_argument_get_no_hint
    assert_empty(hints(<<~OUTPUT))
      src_haxe/A.hx:17: characters 51-53 : Object requires field todos
      src_haxe/A.hx:17: characters 51-53 : ... For function argument 'options'
    OUTPUT
    assert_empty(hints("src_haxe/A.hx:17: characters 51-53 : Object requires field todos"))
  end

  def test_extra_template_local
    hint = only_hint(<<~OUTPUT)
      src_haxe/A.hx:16: characters 67-72 : { todos : Array<models.Todo>, extra : Int } has extra field extra
      src_haxe/A.hx:16: characters 67-72 : ... For function argument 'locals'
    OUTPUT

    assert_includes(hint, "The render passes `extra`, which the template's locals type does not declare.")
  end

  def test_unknown_column_in_a_typed_query
    hint = only_hint(<<~OUTPUT)
      src_haxe/A.hx:15: characters 11-35 : Could not find a suitable overload, reasons follow
      src_haxe/A.hx:15: characters 11-35 : Overload resolution failed for (attrs : { ?title : Null<String> }) -> rails.active_record.Relation<models.Todo, { ?title : Null<String> }>
      src_haxe/A.hx:15: characters 23-28 : { titel : String } has extra field titel
      src_haxe/A.hx:15: characters 23-28 : ... For function argument 'attrs'
      src_haxe/A.hx:15: characters 11-35 : End of overload failure reasons
    OUTPUT

    assert_equal("src_haxe/A.hx:15: `titel` is not a model column. Use the camelCase name of a field that the model declares.", hint)
  end

  def test_unknown_column_in_a_query_on_a_relation
    hint = only_hint(<<~OUTPUT)
      src_haxe/A.hx:15: characters 11-40 : Could not find a suitable overload, reasons follow
      src_haxe/A.hx:15: characters 11-40 : Overload resolution failed for (criteria : rails.active_record.Relation.TCriteria) -> rails.active_record.Relation<rails.active_record.Relation.TModel, rails.active_record.Relation.TCriteria>
      src_haxe/A.hx:15: characters 28-33 : { titel : String } has extra field titel
      src_haxe/A.hx:15: characters 28-33 : ... For function argument 'criteria'
    OUTPUT

    assert_equal("src_haxe/A.hx:15: `titel` is not a model column. Use the camelCase name of a field that the model declares.", hint)
  end

  def test_extra_field_of_a_plain_haxe_call_gets_no_hint
    assert_empty(hints(<<~OUTPUT))
      src_haxe/A.hx:15: characters 23-28 : { titel : String } has extra field titel
      src_haxe/A.hx:15: characters 23-28 : ... For function argument 'attrs'
    OUTPUT
  end

  def test_unknown_model_field
    ref = only_hint("src_haxe/A.hx:10: characters 18-23 : { title : rails.active_record.Field<models.Todo, String>, id : rails.active_record.Field<models.Todo, Int> } has no field titel")
    instance = only_hint("src_haxe/A.hx:11: characters 16-21 : models.Todo has no field titel")

    [ref, instance].each do |hint|
      assert_includes(hint, "`titel` is not a column of models.Todo.")
      assert_includes(hint, "`@:railsColumn`")
    end
  end

  def test_unknown_template_local
    hint = only_hint("src_haxe/A.hx:14: characters 18-23 : views.TodoSummaryLocals has no field todoz (Suggestion: todos)")

    assert_includes(hint, "The template reads `todoz`, which its locals type views.TodoSummaryLocals does not declare.")
  end

  def test_unterminated_markup_literal
    hint = only_hint("src_haxe/views/TodoView.hx:4: character 10 : Unterminated markup literal")

    assert_match(/\Asrc_haxe\/views\/TodoView\.hx:4: Haxe did not find the end of the markup\./, hint)
    ["`<partial ...></partial>`", "`<>...</>`", "`Template.of(View)`"].each { |fix| assert_includes(hint, fix) }
  end

  def test_pretty_report_format
    hint = only_hint(<<~OUTPUT)
      \e[30;41m ERROR \e[0m src_haxe/views/TodoView.hx:4: characters 36-47

       4 | \e[2m  return H.linkTo("Home", \e[0m\e[1mRoutes.missingPath\e[0m\e[2m(), []);\e[0m
         |                                    \e[31m^^^^^^^^^^^\e[0m
         | Class<routes.Routes> has no field missingPath
    OUTPUT

    assert_match(/\Asrc_haxe\/views\/TodoView\.hx:4: `missingPath` is not a route helper\./, hint)
  end

  def test_other_errors_get_no_hint
    assert_empty(hints(<<~OUTPUT))
      src_haxe/A.hx:3: characters 9-15 : String should be Int
      src_haxe/A.hx:4: characters 3-8 : Class<Helper> has no field missingPath
      src_haxe/A.hx:5: characters 3-8 : Unknown identifier : todo
      src_haxe/A.hx:6: characters 3-8 : app.Widget has no field titel
      src_haxe/A.hx:7: characters 3-8 : Not enough arguments, expected count:Int
    OUTPUT
    assert_empty(hints(""))
    assert_empty(hints(nil))
  end

  def test_a_repeated_mistake_gets_one_hint_and_the_list_is_bounded
    same = "src_haxe/A.hx:11: characters 16-21 : models.Todo has no field titel\n" * 3
    many = (1..20).map { |line| "src_haxe/A.hx:#{line}: characters 16-21 : models.Todo has no field titel" }.join("\n")

    assert_equal(1, hints(same).length)
    assert_equal(HXRuby::DiagnosticHints::LIMIT, hints(many).length)
  end

  def test_messages_carry_the_hint_prefix
    messages = HXRuby::DiagnosticHints.messages("src_haxe/A.hx:11: characters 16-21 : models.Todo has no field titel", root: @root)

    assert_equal(1, messages.length)
    assert(messages.first.start_with?("hint: src_haxe/A.hx:11: "))
  end

  def test_rake_compile_keeps_the_compiler_output_and_adds_the_hint_after_it
    error = "src_haxe/views/TodoView.hx:4: characters 36-47 : Class<routes.Routes> has no field missingPath"
    failure, out, err = compile_with_fake_haxe("#!/bin/sh\necho compiling\necho '#{error}' >&2\nexit 1\n")

    assert_match(/Command failed with status \(1\)/, failure.message)
    assert_equal("compiling\n", out)
    lines = err.lines.map(&:chomp)
    assert_equal(error, lines[0])
    assert_match(/\A\[hxruby\] hint: src_haxe\/views\/TodoView\.hx:4: `missingPath` is not a route helper\./, lines[1])
    assert_equal(2, lines.length)
  end

  def test_rake_compile_adds_nothing_for_an_unknown_error_or_a_passing_build
    error = "src_haxe/views/TodoView.hx:4: characters 3-9 : String should be Int"
    failure, _out, err = compile_with_fake_haxe("#!/bin/sh\necho '#{error}' >&2\nexit 1\n")

    assert_match(/Command failed with status \(1\)/, failure.message)
    assert_equal("#{error}\n", err)

    failure, out, err = compile_with_fake_haxe("#!/bin/sh\necho done\nexit 0\n")
    assert_nil(failure)
    assert_equal("done\n", out)
    assert_equal("", err)
  end

  private

  def hints(output)
    HXRuby::DiagnosticHints.hints(output, root: @root)
  end

  def only_hint(output)
    found = hints(output)
    assert_equal(1, found.length, "expected one hint, got: #{found.inspect}")
    found.first
  end

  def write(relative, content)
    path = File.join(@root, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end

  # Runs `HXRuby::Tasks.compile_haxe` in the app directory with `haxe` replaced
  # by the given script. Returns the raised error (or nil) and both streams.
  def compile_with_fake_haxe(script)
    bin = File.join(@root, "bin")
    write("bin/haxe", script)
    FileUtils.chmod(0o755, File.join(bin, "haxe"))
    write("build.hxml", "-cp src_haxe\n-main Main\n")
    failure = nil
    previous_path = ENV["PATH"]
    out, err = capture_subprocess_io do
      Dir.chdir(@root) do
        ENV["PATH"] = "#{bin}#{File::PATH_SEPARATOR}#{previous_path}"
        HXRuby::Tasks.compile_haxe("build.hxml")
      rescue RuntimeError => error
        failure = error
      ensure
        ENV["PATH"] = previous_path
      end
    end
    [failure, out, err]
  end
end
