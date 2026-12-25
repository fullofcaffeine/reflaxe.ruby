# frozen_string_literal: true

require "date"
require "yaml"
require "set"

module HXRuby
  # Reads the YAML locale files of a Rails app without a boot of Rails, and
  # gives the shape of each text: the values that it takes, and whether it is
  # HTML. `HXRuby::Generators::Translations` writes that shape as Haxe, and
  # `problems` compares the locales with each other.
  #
  # The rules are those of the i18n gem and of Rails, and
  # test/fixtures/rails_translations/rails/test/locale_files_test.rb runs them
  # against the gem:
  # - a file has the locale at its top, and a later file replaces a text of an
  #   earlier one;
  # - `%{name}` and `%<name>.2f` take a value, and `%%` is a percent sign;
  # - a level whose keys are plural forms is one text that takes `count`;
  # - a key that is `html` or ends with `_html` is HTML.
  class LocaleFiles
    class Error < StandardError; end

    DEFAULT_PATHS = ["config/locales"].freeze
    # Where gems keep locale files: `config/locales` in an engine such as
    # devise, `rails/locale` in rails-i18n, and `lib/*/locale` in the gems of
    # Rails and in will_paginate.
    GEM_PATHS = "{config/locales,rails/locale,lib/**/locale,lib/**/locales}/**/*.{yml,yaml}"
    PLURAL_FORMS = %w[zero one two few many other 0 1].freeze
    # `I18n::RESERVED_KEYS` of i18n 1.15, and `locale`, which `t` takes itself.
    # The gem raises I18n::ReservedInterpolationKey for `%{scope}`.
    RESERVED_VALUES = %w[
      cascade deep_interpolation skip_interpolation default exception_handler fallback fallback_in_progress
      fallback_original_locale format object raise resolve scope separator throw locale
    ].freeze
    # `I18n::DEFAULT_INTERPOLATION_PATTERNS`.
    VALUE = /%%|%\{([\w|]+)\}|%<(\w+)>[^\d]*?\d*\.?\d*([bBdiouxXeEfgGcps])/
    # The levels that Rails and its gems own. An app often copies them for
    # another language, so a key there is no leftover.
    RAILS_LEVELS = %w[date time datetime number support errors activerecord activemodel helpers i18n devise views].freeze
    DEFAULT_LOCALE = /^\s*(?:config\.i18n|I18n)\.default_locale\s*=\s*:?["']?([A-Za-z][\w-]*)/

    # One text. `values` maps each Ruby name to :text, :int or :float. `type`
    # is :text, or the class of another YAML value: :int, :float, :bool, or
    # [:list, optional] for a list of texts.
    Text = Struct.new(:values, :html, :plural, :type, keyword_init: true) do
      # A text that `I18n.lookup` can return as it is.
      def plain?
        type == :text && !html && !plural && values.empty?
      end
    end

    Problem = Struct.new(:locale, :kind, :keys, :message, keyword_init: true)

    attr_reader :root, :default_locale, :notices

    def initialize(root: Dir.pwd, paths: DEFAULT_PATHS, gems: [], default_locale: nil)
      @root = File.expand_path(root)
      @paths = paths
      @gems = gems
      @default_locale = (default_locale || self.class.configured_locale(@root) || "en").to_s
      @notices = []
      @app = {}
      @all = {}
      @sources = {}
      @gem_directories = @gems.to_h { |name| [name, gem_directory(name)] }
      files = app_files
      raise Error, "no YAML file in #{@paths.join(", ")}. Rails reads the texts of the app from config/locales" if files.empty?

      files.each { |file| read(file, @app) }
      raise Error, "#{@paths.join(", ")} has no texts for the default locale #{@default_locale}. Name it with --locale (LOCALE=... for the Rake task)" unless @app.key?(@default_locale)

      gem_files.each { |file| read(file, @all, only: @app.keys) }
      @app.each { |locale, tree| @all[locale] = merge(@all[locale] || {}, tree) }
    end

    # The locale that `config.i18n.default_locale = :de` names, or nil. A
    # value that Ruby computes is not found, so the generator has an option.
    def self.configured_locale(root)
      files = [File.join(root, "config", "application.rb"), *Dir.glob(File.join(root, "config", "initializers", "**", "*.rb")).sort]
      files.each do |file|
        found = File.file?(file) && File.read(file, encoding: Encoding::UTF_8).scrub[DEFAULT_LOCALE, 1]
        return found if found
      end
      nil
    end

    # The files of the app, in the order in which Rails loads them.
    def app_files
      @paths.flat_map { |path| Dir.glob(File.join(File.expand_path(path, @root), "**", "*.{yml,yaml}")).sort }
    end

    # The locales that the app itself has texts for, the default one first.
    def locales
      [@default_locale, *(@app.keys - [@default_locale]).sort]
    end

    # The texts of the default locale: a Hash of levels, with a Text for each text.
    def shape
      @shape ||= shape_of(@all.fetch(@default_locale), [])
    end

    # What a user of another locale sees wrong. Nothing here is an error for
    # the Haxe compiler: an app can have a translation that is not complete.
    def problems
      known = texts(shape)
      own = texts(shape_of(@app.fetch(@default_locale), [], quiet: true)).keys & known.keys
      locales.flat_map do |locale|
        other = locale == @default_locale ? known : texts(shape_of(@all.fetch(locale), [], quiet: true))
        found = plural_problems(locale, other.keys)
        next found if locale == @default_locale

        missing = own - other.keys
        if missing.any?
          found.unshift(problem(locale, :missing, missing, "#{locale} has no text for #{missing.length} of #{own.length} keys of #{@default_locale}: #{list(missing)}. " \
            "Rails shows a fallback if config.i18n.fallbacks is on, and `Translation missing` if not."))
        end
        found + value_problems(locale, known, other) + leftover_problems(locale, known)
      end
    end

    def rubies
      @paths.flat_map { |path| Dir.glob(File.join(File.expand_path(path, @root), "**", "*.rb")).sort }.map { |path| relative(path) }
    end

    private

    def gem_directory(name)
      spec = Gem.loaded_specs[name] || Gem::Specification.find_by_name(name)
      spec.full_gem_path
    rescue Gem::LoadError
      raise Error, "the gem #{name} is not in the bundle"
    end

    # A gem such as rails-i18n has a file for each of 100 languages, so only
    # the files that name a locale of the app are read.
    def gem_files
      @gem_directories.flat_map do |name, directory|
        files = Dir.glob(File.join(directory, GEM_PATHS)).sort
        notice("the gem #{name} has no YAML locale file") if files.empty?
        files.select { |file| (file.delete_prefix(directory).split("/") + File.basename(file).split(".")).intersect?(@app.keys) }
      end
    end

    def read(file, trees, only: nil)
      data = YAML.safe_load(File.read(file, encoding: Encoding::UTF_8), permitted_classes: [Symbol, Date, Time], aliases: true, filename: relative(file))
      return if data.nil?
      raise Error, "#{relative(file)} has no locale at its top" unless data.is_a?(Hash)

      data.each do |locale, tree|
        locale = locale.to_s
        next if only && !only.include?(locale)
        next unless tree.nil? || tree.is_a?(Hash)

        trees[locale] = merge(trees[locale] || {}, normalize(tree || {}, [locale], relative(file)))
      end
    rescue Psych::Exception => error
      raise Error, "#{relative(file)} is no valid YAML: #{error.message.delete_prefix("(#{relative(file)}): ")}"
    end

    # The keys as Rails looks them up. YAML reads `no:` and `yes:` as Booleans,
    # and i18n splits a key at each dot, so no lookup finds these texts.
    def normalize(tree, path, file)
      tree.each_with_object({}) do |(key, value), result|
        if key == true || key == false
          notice("#{file}: YAML reads the key `#{key ? "yes" : "no"}` in #{path.join(".")} as a Boolean, and Rails does not find it. Put the key in quotes.")
        elsif key.to_s.include?(".") || key.to_s.empty?
          notice("#{file}: Rails does not find the key #{key.to_s.inspect} in #{path.join(".")}, because a dot separates the levels.")
        else
          name = key.to_s
          @sources[[*path, name].join(".")] = file
          result[name] = value.is_a?(Hash) ? normalize(value, [*path, name], file) : value
        end
      end
    end

    def merge(left, right)
      left.merge(right) { |_key, old, new| old.is_a?(Hash) && new.is_a?(Hash) ? merge(old, new) : new }
    end

    def shape_of(tree, path, quiet: false)
      tree.each_with_object({}) do |(key, value), result|
        shape = node(key, value, [*path, key], quiet)
        result[key] = shape if shape
      end
    end

    def node(key, value, path, quiet)
      value = target(value) if value.is_a?(Symbol)
      return shape_of(value, path, quiet: quiet).then { |level| level unless level.empty? } if value.is_a?(Hash) && !plural?(value)

      html = key.match?(/(?:_|\b)html\z/)
      type, texts = content(value)
      if type.nil?
        notice("#{path.join(".")} has no text, so Rails treats it as missing.", quiet) if value.nil?
        notice("#{path.join(".")} is a #{value.class}, which no text can be.", quiet) unless value.nil?
        return
      end
      plural = value.is_a?(Hash)
      values = values_of(texts, plural)
      refused = values.keys.find { |name| RESERVED_VALUES.include?(name) || name.include?("|") }
      if refused
        notice("#{path.join(".")} uses %{#{refused}}. The i18n gem keeps that name for itself, so no call can give the value.", quiet)
        return
      end
      Text.new(values: values, html: html, plural: plural, type: type)
    end

    # `title: :"todos.index.title"` is a reference to another key.
    def target(name)
      seen = []
      while name.is_a?(Symbol) && !seen.include?(name)
        seen << name
        name = @all.fetch(@default_locale, {}).dig(*name.to_s.split("."))
      end
      name.is_a?(Symbol) ? nil : name
    rescue TypeError
      nil
    end

    def plural?(value)
      value.key?("other") && value.keys.all? { |key| PLURAL_FORMS.include?(key) } && value.values.all? { |text| text.is_a?(String) || text.nil? }
    end

    def content(value)
      case value
      when String then [:text, [value]]
      when Hash then [:text, value.values.compact]
      when Integer then [:int, []]
      when Float then [:float, []]
      when true, false then [:bool, []]
      when Array then value.all? { |item| item.nil? || item.is_a?(String) } ? [[:list, value.include?(nil)], value.compact] : nil
      end
    end

    # A count that selects a plural form is a whole number. `%<price>.2f`
    # needs a number too, and each other value can be text.
    def values_of(texts, plural)
      values = plural ? { "count" => :int } : {}
      texts.each do |text|
        text.scan(VALUE) do |name, formatted, conversion|
          name ||= formatted
          next if name.nil? || values[name] == :int

          values[name] = case conversion
                         when nil, "s", "p" then values[name] || :text
                         when "f", "e", "E", "g", "G" then :float
                         else :int
                         end
        end
      end
      values
    end

    # Key to Text, for all texts below `level`.
    def texts(level, path = [])
      level.each_with_object({}) do |(key, value), result|
        value.is_a?(Text) ? result[[*path, key].join(".")] = value : result.merge!(texts(value, [*path, key]))
      end
    end

    # The backend of Rails uses `one` for 1 and `other` for all other numbers.
    # The rules of a language come from I18n::Backend::Pluralization, which
    # rails-i18n includes.
    def plural_problems(locale, keys)
      keys.flat_map do |key|
        value = @all.fetch(locale).dig(*key.split("."))
        next [] unless value.is_a?(Hash) && !value["one"] && !value["1"] && !language_rules?

        [problem(locale, :plural, [key], "#{source(locale, key)}#{locale}.#{key} has no `one` form, so Rails raises I18n::InvalidPluralizationData for a count of 1.")]
      end
    end

    def language_rules?
      return @language_rules if defined?(@language_rules)

      @language_rules = Gem.loaded_specs.key?("rails-i18n") ||
        Dir.glob(File.join(@root, "config", "**", "*.rb")).any? { |file| File.read(file).scrub.include?("Backend::Pluralization") }
    end

    def value_problems(locale, known, other)
      (known.keys & other.keys).flat_map do |key|
        unknown = other[key].values.keys - known[key].values.keys
        next [] if unknown.empty?

        [problem(locale, :value, [key], "#{source(locale, key)}#{locale}.#{key} uses #{unknown.map { |name| "%{#{name}}" }.join(" and ")}, which #{@default_locale} does not have. " \
          "Haxe takes the values from #{@default_locale}, so the call does not give this one and Rails raises I18n::MissingInterpolationArgument.")]
      end
    end

    # A key of a renamed text stays in the other languages.
    def leftover_problems(locale, known)
      left = texts(shape_of(@app.fetch(locale), [], quiet: true)).keys.reject { |key| known.key?(key) || RAILS_LEVELS.include?(key[/\A[^.]+/]) }
      return [] if left.empty?

      [problem(locale, :leftover, left, "#{locale} has #{left.length == 1 ? "a text" : "#{left.length} texts"} that #{@default_locale} does not have: #{list(left)}. Haxe does not know #{left.length == 1 ? "it" : "them"}.")]
    end

    def problem(locale, kind, keys, message)
      Problem.new(locale: locale, kind: kind, keys: keys, message: message)
    end

    def source(locale, key)
      file = @sources["#{locale}.#{key}"]
      file ? "#{file}: " : ""
    end

    def list(keys)
      keys.length > 8 ? "#{keys.first(8).join(", ")} and #{keys.length - 8} more" : keys.join(", ")
    end

    def notice(text, quiet = false)
      @notices << text unless quiet || @notices.include?(text)
    end

    def relative(path)
      path.delete_prefix("#{@root}/")
    end
  end
end
