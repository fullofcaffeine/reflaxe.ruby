# frozen_string_literal: true

# HXRuby::LocaleFiles, the generator `hxruby:translations`, its refresh and its
# hints (`npm run test:translations`). scripts/ci/rails-translations.js compares
# the rules with the i18n gem and runs the result in Rails.

require "fileutils"
require "minitest/autorun"
require "stringio"
require "tmpdir"
require "hxruby/diagnostic_hints"
require "hxruby/tasks"

class TranslationsTest < Minitest::Test
  Translations = HXRuby::Generators::Translations
  TEXTS = "src_haxe/i18n/Texts.hx"

  def setup
    @root = File.realpath(Dir.mktmpdir("hxruby-translations."))
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def test_the_shape_of_each_kind_of_text
    source = generate(<<~YAML)
      en:
        plain: "100%% sure"
        named: "%{first_name} and %{first_name}"
        formatted: "%<price>.2f for %<number>d"
        files: { zero: none, one: "one in %{dir}", other: "%{count} in %{dir}" }
        numbered: { "0": none, "1": one, other: many }
        not_plural: { one: { two: x }, other: y }
        intro_html: "%{name}"
        help:
          html: "<b>Help</b>"
        size: 3
        ratio: 1.5
        on_top: true
        days: [~, Mon]
        steps_html: [a, b]
        empty: ""
    YAML

    assert_includes source, 'function plain():String'
    assert_includes source, 'function named(values:{@:native("first_name") var firstName:TextValue;}):String'
    assert_includes source, 'function formatted(values:{price:Float, number:Int}):String'
    assert_includes source, 'function files(values:{count:Int, dir:TextValue}):String'
    assert_includes source, 'function numbered(values:{count:Int}):String'
    assert_includes source, 'var notPlural(default, never):Texts_notPlural'
    assert_includes source, 'function introHtml(values:{name:HtmlValue}):SafeHtml'
    assert_includes source, '@:railsText("help.html") public function html():SafeHtml'
    assert_includes source, 'function size():Int'
    assert_includes source, 'function ratio():Float'
    assert_includes source, 'function onTop():Bool'
    assert_includes source, 'function days():Array<Null<String>>'
    assert_includes source, 'function stepsHtml():Array<SafeHtml>'
    assert_includes source, 'function empty():String'
  end

  def test_the_names_of_keys_that_are_no_haxe_names
    source = generate(<<~YAML)
      en:
        new: New
        404: Not found
        "due date": Due
        due_on: A
        dueOn: B
        "50% off": C
    YAML

    assert_includes source, '@:railsText("new") public static function new_()'
    assert_includes source, '@:railsText("404") public static function _404()'
    assert_includes source, '@:railsText("due date") public static function dueDate()'
    assert_includes source, '@:railsText("dueOn") public static function dueOn()'
    assert_includes source, '@:railsText("due_on") public static function dueOn_()'
    assert_includes source, '@:railsText("50% off") public static function _50Off()'
  end

  def test_keys_that_rails_does_not_find_are_reported
    write("config/locales/en.yml", <<~YAML)
      en:
        answer:
          no: "No"
          "a.b": x
          later:
        scoped: "%{scope}"
    YAML
    files = HXRuby::LocaleFiles.new(root: @root)

    assert_empty files.shape
    text = files.notices.join("\n")
    assert_includes text, "YAML reads the key `no` in en.answer as a Boolean"
    assert_includes text, 'does not find the key "a.b"'
    assert_includes text, "answer.later has no text"
    assert_includes text, "scoped uses %{scope}"
  end

  def test_a_reference_has_the_shape_of_its_target_and_a_loop_is_no_text
    source = generate(<<~YAML)
      en:
        a: :"b.c"
        b: { c: "%{name}" }
        x: :y
        y: :x
    YAML

    assert_includes source, 'function a(values:{name:TextValue}):String'
    refute_includes source, '"x"'
  end

  def test_a_later_file_replaces_a_text_of_an_earlier_one
    write("config/locales/a.yml", "en:\n  a: x\n  b: x\n")
    write("config/locales/sub/b.yml", "en:\n  a: \"%{name}\"\n")
    source = HXRuby::Generators::Translations.new(options).render

    assert_includes source, "function a(values:{name:TextValue})"
    assert_includes source, "function b()"
  end

  def test_the_default_locale_comes_from_the_app
    write("config/application.rb", "# config.i18n.default_locale = :fr\n    config.i18n.default_locale = :de\n")
    write("config/locales/de.yml", "de:\n  a: x\n")

    assert_equal "de", HXRuby::LocaleFiles.new(root: @root).default_locale
    error = assert_raises(HXRuby::Generators::Error) { Translations.new(options(locale: "fr")) }
    assert_includes error.message, "no texts for the default locale fr"
  end

  def test_the_report_of_the_other_locales
    write("config/locales/en.yml", "en:\n  a: \"%{name}\"\n  b: x\n  n: { one: x, other: y }\n")
    write("config/locales/de.yml", "de:\n  a: \"%{vorname}\"\n  n: { other: y }\n  old: x\n  date: { order: [day] }\n")
    problems = HXRuby::LocaleFiles.new(root: @root).problems

    assert_equal %i[missing plural value leftover], problems.map(&:kind)
    assert_equal [["b"], ["n"], ["a"], ["old"]], problems.map(&:keys)
    assert_equal ["de"], problems.map(&:locale).uniq
  end

  def test_languages_without_the_form_one_need_the_pluralization_backend
    write("config/locales/en.yml", "en:\n  n: { one: x, other: y }\n")
    write("config/locales/ja.yml", "ja:\n  n: { other: y }\n")
    assert_equal [:plural], HXRuby::LocaleFiles.new(root: @root).problems.map(&:kind)

    write("config/initializers/locale.rb", "I18n::Backend::Simple.include(I18n::Backend::Pluralization)\n")
    assert_empty HXRuby::LocaleFiles.new(root: @root).problems
  end

  def test_the_generator_does_not_replace_a_file_of_the_app
    write("config/locales/en.yml", "en:\n  a: x\n")
    write(TEXTS, "package i18n;\n")

    assert_raises(HXRuby::Generators::Error) { Translations.new(options).write }
    assert_equal "package i18n;\n", read(TEXTS)
  end

  def test_refresh_writes_a_changed_key_and_not_a_changed_sentence
    generate("en:\n  a: x\n", gems: [], package: "app.texts", locale: "en")
    out = StringIO.new
    refresh = Translations::Refresh.new(root: @root, out: out, err: out)
    refresh.call
    write("config/locales/en.yml", "en:\n  a: another sentence\n")
    before = File.stat(File.join(@root, TEXTS)).ino
    refresh.call
    assert_equal before, File.stat(File.join(@root, TEXTS)).ino
    assert_empty out.string

    write("config/locales/en.yml", "en:\n  a: another sentence\n  b: x\n")
    refresh.call
    assert_includes read(TEXTS), "function b()"
    assert_includes read(TEXTS), "package app.texts;"
    assert_includes read(TEXTS), "default locale en (fixed)"
    assert_includes out.string, "wrote #{TEXTS}"
  end

  def test_refresh_keeps_the_last_good_file
    generate("en:\n  a: x\n")
    good = read(TEXTS)
    err = StringIO.new
    refresh = Translations::Refresh.new(root: @root, out: err, err: err)
    write("config/locales/en.yml", "en:\n  a: \"x\n")
    3.times { refresh.call }
    assert_equal good, read(TEXTS)
    assert_equal 1, err.string.scan("config/locales/en.yml is no valid YAML").length

    write("config/locales/en.yml", "en:\n  b: x\n")
    write(TEXTS, "#{good}// edited\n")
    refresh.call
    assert_includes err.string, "Refusing to overwrite modified RailsHx output"
    assert_includes read(TEXTS), "// edited"
  end

  def test_refresh_does_nothing_without_a_generated_file
    write("config/locales/en.yml", "en:\n  a: \"x\n")
    out = StringIO.new
    Translations::Refresh.new(root: @root, out: out, err: out).call

    assert_empty out.string
  end

  def test_the_watcher_refreshes_before_it_compares_the_files
    generate("en:\n  a: x\n")
    write("build.hxml", "-cp src_haxe\n")
    built = []
    target = HXRuby::DevelopmentWatcher.target(name: :server, hxml: "build.hxml", root: @root, environment: {}, compile: -> { built << read(TEXTS) })
    out = StringIO.new
    refresh = Translations::Refresh.new(root: @root, out: out, err: out)
    watcher = HXRuby::DevelopmentWatcher.new(targets: [target], debounce: 0, out: out, err: out, refresh: refresh)
    watcher.prime!
    write("config/locales/en.yml", "en:\n  a: new sentence\n")
    assert_empty watcher.poll_once(now: 1)
    write("config/locales/en.yml", "en:\n  b: x\n")
    assert_equal [:server], watcher.poll_once(now: 2) + watcher.poll_once(now: 3)
    assert_includes built.last, "function b()"
  end

  def test_clean_keeps_the_generated_file
    generate("en:\n  a: x\n")
    HXRuby::Generators::Common.clean_owned_outputs(@root)

    assert File.file?(File.join(@root, TEXTS))
  end

  def test_the_hints
    generate("en:\n  notes:\n    index:\n      title: x\n      count: { one: x, other: y }\n    new:\n      heading: x\n")
    write("src_haxe/A.hx", "Texts.notes.index.count();\nother({values: 1});\n")

    assert_includes hint("src_haxe/A.hx:1: characters 1-2 : i18n._Texts.Texts_notes_index has no field titel"), "Did you mean `title`?"
    assert_includes hint("src_haxe/A.hx:1: characters 1-2 : i18n._Texts.Texts_notes_index has no field heading"), "The locale file has it as notes.new.heading."
    assert_includes hint("src_haxe/A.hx:1: characters 1-2 : Class<i18n.Texts> has no field note"), "Did you mean `notes`?"
    assert_includes hint("src_haxe/A.hx:1: characters 1-2 : Not enough arguments, expected values:{ count : Int }"), "The text has values"
    assert_includes hint("src_haxe/A.hx:1: characters 1-2 : Object requires field count\nsrc_haxe/A.hx:1: characters 1-2 : ... For function argument 'values'"), "a value for `count`"
    assert_includes hint("src_haxe/A.hx:1: characters 1-2 : { x : Int, count : Int } has extra field x\nsrc_haxe/A.hx:1: characters 1-2 : ... For function argument 'values'"), "no value `x`"
    assert_nil hint("src_haxe/A.hx:2: characters 1-2 : Not enough arguments, expected values:{ count : Int }")
    assert_nil hint("src_haxe/A.hx:1: characters 1-2 : Class<app.Other> has no field note")
  end

  def test_the_rake_report
    write("config/locales/en.yml", "en:\n  a: x\n  b: y\n")
    write("config/locales/de.yml", "de:\n  a: x\n")

    out, = capture_io { Dir.chdir(@root) { HXRuby::Tasks.check_translations } }
    assert_includes out, "[hxruby:translations] de has no text for 1 of 2 keys of en: b."
    with_env("STRICT" => "1") do
      _, err = capture_io { Dir.chdir(@root) { assert_raises(SystemExit) { HXRuby::Tasks.check_translations } } }
      assert_includes err, "1 problem"
    end
  end

  private

  def options(more = {})
    { output: TEXTS, package: "i18n", class_name: "Texts", root: @root, paths: ["config/locales"], gems: [], locale: nil, force: false }.merge(more)
  end

  def generate(yaml, more = {})
    write("config/locales/en.yml", yaml)
    Translations.new(options(more)).write
    read(TEXTS)
  end

  def hint(output)
    HXRuby::DiagnosticHints.hints(output, root: @root).first
  end

  def write(path, text)
    path = File.join(@root, path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
  end

  def read(path)
    File.read(File.join(@root, path))
  end

  def with_env(values)
    old = values.keys.to_h { |name| [name, ENV[name]] }
    ENV.update(values)
    yield
  ensure
    ENV.update(old)
  end
end
