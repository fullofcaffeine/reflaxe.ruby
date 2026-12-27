# frozen_string_literal: true

require "optparse"
require_relative "common"
require_relative "../locale_files"

module HXRuby
  module Generators
    # Writes the texts of the locale files as Haxe extern classes, so that
    # `Texts.todos.index.title()` completes in the editor and a wrong key does
    # not compile. The file holds the keys and the values of each text, not the
    # text itself: a changed sentence gives the same file, and Haxe compiles
    # nothing again.
    #
    # The file names its inputs in one comment line. `refresh` reads them there,
    # so the Rake tasks and the watcher keep the file up to date without a
    # configuration file.
    class Translations
      KIND = "translation_extern"
      SOURCE = "hxruby:translations"
      DEFAULT_OUTPUT = "src_haxe/i18n/Texts.hx"
      INPUTS = %r{^// Inputs: (?<paths>.+?); default locale (?<locale>\S+)(?<fixed> \(fixed\))?(?:; gems (?<gems>.+))?$}
      HAXE_TYPES = { text: "String", int: "Int", float: "Float", bool: "Bool" }.freeze

      def self.run(argv)
        new(parse(argv)).run
      end

      def self.parse(argv)
        options = { output: DEFAULT_OUTPUT, package: "i18n", class_name: "Texts", root: nil, paths: LocaleFiles::DEFAULT_PATHS, gems: [], locale: nil, force: false }
        OptionParser.new do |parser|
          parser.on("--output PATH") { |value| options[:output] = value }
          parser.on("--package NAME") { |value| options[:package] = value }
          parser.on("--class NAME") { |value| options[:class_name] = value }
          parser.on("--root PATH") { |value| options[:root] = value }
          parser.on("--paths LIST") { |value| options[:paths] = Common.split_csv(value) }
          parser.on("--gems LIST") { |value| options[:gems] = Common.split_csv(value) }
          parser.on("--locale NAME") { |value| options[:locale] = value }
          parser.on("--force") { options[:force] = true }
        end.parse!(argv)
        options
      end

      # The generated files that the manifest of the app lists.
      def self.outputs(root)
        manifest = Common.read_manifest(root)
        manifest.fetch("outputs").select { |entry| entry["source"] == SOURCE }.map { |entry| File.expand_path(entry["output"], root) }.select { |path| File.file?(path) }
      end

      # The generator with the options that `path` was written with.
      def self.of_file(path, root)
        source = File.read(path, encoding: Encoding::UTF_8)
        inputs = INPUTS.match(source)
        class_name = source[/^extern class (\w+) \{/, 1]
        raise Error, "#{Common.relative_path(root, path)} does not name its locale files. Run bin/rails generate #{SOURCE} again." if inputs.nil? || class_name.nil?

        new({
          output: path, package: source[/\Apackage ([\w.]*);/, 1].to_s, class_name: class_name, root: root, force: false,
          paths: Common.split_csv(inputs[:paths]), gems: Common.split_csv(inputs[:gems]), locale: inputs[:fixed] && inputs[:locale]
        })
      end

      # Writes each generated file again whose keys changed. Returns their paths.
      def self.refresh(root)
        root = File.expand_path(root)
        outputs(root).filter_map do |path|
          generator = of_file(path, root)
          next if generator.current?

          generator.write
          Common.relative_path(root, path)
        end
      end

      # Keeps the generated files of one app up to date. A poll costs a few
      # `stat` calls, and it reads the locale files only after a change. A
      # problem is a warning and the last good file stays: a half-typed YAML
      # file or an edited extern must not stop a compile.
      class Refresh
        def initialize(root:, out: $stdout, err: $stderr)
          @root = File.expand_path(root)
          @out = out
          @err = err
          @state = nil
        end

        def call
          state = current_state
          return if state == @state

          Translations.refresh(@root).each { |path| @out.puts("[hxruby] The keys of the locale files changed: wrote #{path}.") }
          # The write changed the manifest too.
          @state = current_state
        rescue Error, SystemCallError => error
          @state = state
          @err.puts("[hxruby] WARN: the typed texts were not updated: #{error.message}")
        end

        private

        def current_state
          manifest = stat(Common.manifest_path(@root))
          if manifest != @manifest
            @manifest = manifest
            @directories = nil
          end
          @directories ||= manifest ? locale_directories : []
          return [] if @directories.empty?

          files = @directories.flat_map { |directory| Dir.glob(File.join(directory, "**", "*.{yml,yaml}")).sort }
          [manifest, *[*files, File.join(@root, "config", "application.rb")].map { |file| [file, stat(file)] }]
        end

        def locale_directories
          Translations.outputs(@root).flat_map do |path|
            Common.split_csv(INPUTS.match(File.read(path, encoding: Encoding::UTF_8))&.[](:paths) || LocaleFiles::DEFAULT_PATHS.join(","))
          end.uniq.map { |path| File.expand_path(path, @root) }
        rescue Error
          []
        end

        def stat(path)
          found = File.stat(path)
          [found.mtime.to_f, found.size, found.ino]
        rescue SystemCallError
          nil
        end
      end

      attr_reader :files, :output

      def initialize(options)
        @output = File.expand_path(options.fetch(:output), options[:root] || Dir.pwd)
        @root = File.expand_path(options[:root] || app_root(@output))
        @package_name = options.fetch(:package)
        @class_name = options.fetch(:class_name)
        raise Error, "#{@class_name.inspect} is no Haxe class name" unless @class_name.match?(/\A[A-Z]\w*\z/)
        raise Error, "#{@package_name.inspect} is no Haxe package" unless @package_name.match?(/\A(?:[a-z_]\w*(?:\.[a-z_]\w*)*)?\z/)

        @force = options.fetch(:force)
        @locale = options[:locale]
        @paths = options.fetch(:paths)
        @gems = options.fetch(:gems)
        @files = LocaleFiles.new(root: @root, paths: @paths, gems: @gems, default_locale: @locale)
      rescue LocaleFiles::Error => error
        raise Error, error.message
      end

      def run
        write
        notices.each { |text| warn "[hxruby] translations: #{text}" }
        @files.problems.each { |problem| warn "[hxruby] translations: #{problem.message}" }
      end

      def write
        Common.write_file(@output, render, force: @force, root: @root, kind: KIND, source: SOURCE)
      end

      def current?
        File.file?(@output) && File.read(@output, encoding: Encoding::UTF_8) == render
      end

      def notices
        ruby = @files.rubies
        ruby = ruby.empty? ? [] : ["#{ruby.join(", ")}: the generator reads YAML only, so Haxe does not know the texts of a Ruby file."]
        render
        @files.notices + ruby
      end

      def render
        @render ||= begin
          @classes = []
          @names = {}
          fields = level_fields(@files.shape, [])
          [header, *@classes, root_class(fields), locales_class, ""].join("\n")
        end
      end

      private

      # The directory that holds `src_haxe`, as the route generator finds it.
      def app_root(path)
        head, found, = path.rpartition("/src_haxe/")
        found.empty? ? Dir.pwd : head
      end

      def header
        inputs = "#{@paths.join(", ")}; default locale #{@files.default_locale}#{" (fixed)" if @locale}#{"; gems #{@gems.join(", ")}" if @gems.any?}"
        <<~HAXE
          package#{" #{@package_name}" unless @package_name.empty?};

          import rails.action_view.SafeHtml;
          import rails.i18n.HtmlValue;
          import rails.i18n.Locale;
          import rails.i18n.LocalizeFormat;
          import rails.i18n.TextGroup;
          import rails.i18n.TextValue;

          // Generated by HXRuby::Generators::Translations from the locale files.
          // Do not edit it. The `hxruby` Rake tasks write it again when a key changes.
          // Inputs: #{inputs}
        HAXE
      end

      def root_class(fields)
        ["/** The texts of the app: `#{@class_name}.<level>.<key>()` is `t(\"<level>.<key>\")`. **/", "@:railsTexts", "extern class #{@class_name} {", *fields.map { |field| field.gsub("public ", "public static ") }, "}", ""].join("\n")
      end

      # Adds a class for `level` and returns its name. The class of a level comes
      # after those of the levels in it.
      def level_class(level, path)
        fields = level_fields(level, path)
        name = class_name(path)
        group = level.each_value.all? { |value| value.is_a?(LocaleFiles::Text) && value.plain? } ? " extends TextGroup" : ""
        @classes << ["@:railsTexts", "private extern class #{name}#{group} {", *fields, "}", ""].join("\n")
        name
      end

      # `Texts_todos_index`: Haxe prints the name in the message for a wrong key.
      def class_name(path)
        name = [@class_name, *path.map { |key| identifier(key) }].join("_")
        name += "_" while @names.key?(name)
        @names[name] = path
        name
      end

      def level_fields(level, path)
        haxe_names(level.keys).flat_map do |key, name|
          value = level.fetch(key)
          full = [*path, key]
          if value.is_a?(LocaleFiles::Text)
            format_name(full) ? ["\t@:railsTextFormat(#{Common.haxe_string(key)}) public var #{name}(default, never):LocalizeFormat;"] : [text(name, full, value)]
          else
            ["\t@:railsTextGroup(#{Common.haxe_string(full.join("."))}) public var #{name}(default, never):#{level_class(value, full)};"]
          end
        end
      end

      # `date.formats.short` is an argument of `l`, not a text for a user.
      def format_name(path)
        path.length == 3 && path[1] == "formats" && %w[date time].include?(path[0])
      end

      def text(name, path, value)
        type = value.type.is_a?(Array) ? "Array<#{value.type[1] ? "Null<#{result(value)}>" : result(value)}>" : value.type == :text ? result(value) : HAXE_TYPES.fetch(value.type)
        "\t@:railsText(#{Common.haxe_string(path.join("."))}) public function #{name}(#{"values:#{values(value)}" if value.values.any?}):#{type};"
      end

      def result(value)
        value.html ? "SafeHtml" : "String"
      end

      def values(value)
        names = haxe_names(value.values.keys)
        fields = names.map do |ruby, name|
          type = value.values.fetch(ruby)
          type = type == :text ? (value.html ? "HtmlValue" : "TextValue") : HAXE_TYPES.fetch(type)
          [("@:native(#{Common.haxe_string(ruby)}) " unless ruby == name), name, type]
        end
        return "{#{fields.map { |_native, name, type| "#{name}:#{type}" }.join(", ")}}" if fields.none?(&:first)

        "{#{fields.map { |native, name, type| "#{native}var #{name}:#{type};" }.join(" ")}}"
      end

      def locales_class
        fields = haxe_names(@files.locales).flat_map do |locale, name|
          ["\tpublic static var #{name}(get, never):Locale;", "\tstatic extern inline function get_#{name}():Locale return Locale.named(#{Common.haxe_string(locale)});"]
        end
        ["/** The locales that the app has texts for. **/", "extern class #{@class_name == "Texts" ? "Locales" : "#{@class_name}Locales"} {", *fields, "}"].join("\n")
      end

      # Each key with its Haxe name. A name that is already Haxe goes to its own
      # key first, so the order in the file does not decide between `dueOn` and
      # `due_on`.
      def haxe_names(keys)
        taken = keys.select { |key| identifier(key) == key }
        keys.to_h do |key|
          name = identifier(key)
          if name != key
            name += "_" while taken.include?(name)
            taken << name
          end
          [key, name]
        end
      end

      # `due_on` is `dueOn`, `new` is `new_`, and `404` is `_404`.
      def identifier(key)
        name = Common.haxe_method_name(key.gsub(/[^A-Za-z0-9_]+/, "_"))
        name = "_#{name}" if name.empty? || name.match?(/\A\d/)
        Common.haxe_keywords.include?(name) ? "#{name}_" : name
      end
    end
  end
end
