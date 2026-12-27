# frozen_string_literal: true

module HXRuby
  module Generators
    # The plural and the singular of a name, with the rules of Rails.
    #
    # `bin/rails generate` and the Rake tasks run in the app, so Active Support
    # answers with the rules of the app, `config/initializers/inflections.rb`
    # included. Without Active Support (a script of this repository, or a test)
    # the default English rules of Rails below answer.
    #
    # The compiler has the same default rules in
    # `src/reflaxe/ruby/rails/RailsInflections.hx`. It cannot see the rules of the
    # app, so the generators write each table name into the model.
    # `npm run test:rails-association-options` compares the three.
    module Inflections
      module_function

      IRREGULARS = [
        %w[zombie zombies],
        %w[move moves],
        %w[sex sexes],
        %w[child children],
        %w[man men],
        %w[person people],
      ].freeze
      UNCOUNTABLES = /\b(equipment|information|rice|money|species|series|fish|sheep|jeans|police)\z/i

      # Rails tries the last rule first, and these lists have that order.
      SINGULARS = [
        [/(database)s\z/i, '\1'],
        [/(quiz)zes\z/i, '\1'],
        [/(matr)ices\z/i, '\1ix'],
        [/(vert|ind)ices\z/i, '\1ex'],
        [/\A(ox)en/i, '\1'],
        [/(alias|status)(es)?\z/i, '\1'],
        [/(octop|vir)(us|i)\z/i, '\1us'],
        [/\A(a)x[ie]s\z/i, '\1xis'],
        [/(cris|test)(is|es)\z/i, '\1is'],
        [/(shoe)s\z/i, '\1'],
        [/(o)es\z/i, '\1'],
        [/(bus)(es)?\z/i, '\1'],
        [/\A(m|l)ice\z/i, '\1ouse'],
        [/(x|ch|ss|sh)es\z/i, '\1'],
        [/(m)ovies\z/i, '\1ovie'],
        [/(s)eries\z/i, '\1eries'],
        [/([^aeiouy]|qu)ies\z/i, '\1y'],
        [/([lr])ves\z/i, '\1f'],
        [/(tive)s\z/i, '\1'],
        [/(hive)s\z/i, '\1'],
        [/([^f])ves\z/i, '\1fe'],
        [/(^analy)(sis|ses)\z/i, '\1sis'],
        [/(analy|ba|diagno|parenthe|progno|synop|the)(sis|ses)\z/i, '\1sis'],
        [/([ti])a\z/i, '\1um'],
        [/(n)ews\z/i, '\1ews'],
        [/(ss)\z/i, '\1'],
        [/s\z/i, ""],
      ].freeze
      PLURALS = [
        [/(quiz)\z/i, '\1zes'],
        [/\A(oxen)\z/i, '\1'],
        [/\A(ox)\z/i, '\1en'],
        [/\A(m|l)ice\z/i, '\1ice'],
        [/\A(m|l)ouse\z/i, '\1ice'],
        [/(matr|vert|ind)(ix|ex)\z/i, '\1ices'],
        [/(x|ch|ss|sh)\z/i, '\1es'],
        [/([^aeiouy]|qu)y\z/i, '\1ies'],
        [/(hive)\z/i, '\1s'],
        [/([^f])fe\z/i, '\1ves'],
        [/([lr])f\z/i, '\1ves'],
        [/sis\z/i, "ses"],
        [/([ti])a\z/i, '\1a'],
        [/([ti])um\z/i, '\1a'],
        [/(buffal|tomat)o\z/i, '\1oes'],
        [/(bu)s\z/i, '\1ses'],
        [/(alias|status)\z/i, '\1es'],
        [/(octop|vir)i\z/i, '\1i'],
        [/(octop|vir)us\z/i, '\1i'],
        [/\A(ax|test)is\z/i, '\1es'],
        [/s\z/i, "s"],
        [/\z/, "s"],
      ].freeze

      # `categories` for `category`. Both methods take a name in snake case.
      def pluralize(word)
        active_support ? active_support.pluralize(word) : default_pluralize(word)
      end

      # `category` for `categories`.
      def singularize(word)
        active_support ? active_support.singularize(word) : default_singularize(word)
      end

      def default_pluralize(word)
        inflect(word, 0, 1, PLURALS)
      end

      def default_singularize(word)
        inflect(word, 1, 0, SINGULARS)
      end

      # Active Support with the rules of the app. A Rake task loads the app but
      # does not run its initializers, so the file with the rules is loaded here.
      def active_support
        return nil unless defined?(::ActiveSupport::Inflector) && ::ActiveSupport::Inflector.respond_to?(:pluralize)

        load_app_rules unless @loaded_app_rules
        ::ActiveSupport::Inflector
      end

      def load_app_rules
        @loaded_app_rules = true
        app = ::Rails.application if defined?(::Rails) && ::Rails.respond_to?(:application)
        return if app.nil? || !app.respond_to?(:initialized?) || app.initialized?

        rules = File.join(app.root.to_s, "config", "initializers", "inflections.rb")
        load(rules) if File.file?(rules)
      end

      def inflect(word, from, to, rules)
        return word if word.empty? || word.match?(UNCOUNTABLES)

        IRREGULARS.each do |pair|
          form = [pair[from], pair[to]].find { |candidate| word.end_with?(candidate) }
          return word.delete_suffix(form) + pair[to] if form
        end
        pattern, replacement = rules.find { |rule, _text| word.match?(rule) }
        pattern ? word.sub(pattern, replacement) : word
      end
    end
  end
end
