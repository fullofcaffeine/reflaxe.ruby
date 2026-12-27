# frozen_string_literal: true

require_relative "../base"
require "hxruby/generators/translations"

if defined?(Rails::Generators::Base)
  module Hxruby
    class TranslationsGenerator < Rails::Generators::Base
      include GeneratorSupport

      desc "Generate typed Haxe texts from the YAML files in config/locales"
      class_option :output, type: :string, default: HXRuby::Generators::Translations::DEFAULT_OUTPUT, desc: "Output Haxe extern path"
      class_option :package, type: :string, default: "i18n", desc: "Haxe package of the texts"
      class_option :class_name, type: :string, default: "Texts", desc: "Haxe class name of the texts"
      class_option :locale, type: :string, desc: "Default locale, if config/application.rb does not name it as a literal"
      class_option :gems, type: :string, desc: "Gems whose texts the app uses too, for example devise,rails-i18n"
      class_option :paths, type: :string, default: "config/locales", desc: "Directories with locale files, in load order"
      class_option :force, type: :boolean, default: false, desc: "Replace a file that RailsHx does not own or that was edited"

      def generate_translations
        args = [
          "--output", File.expand_path(hxruby_option(:output, HXRuby::Generators::Translations::DEFAULT_OUTPUT), hxruby_destination_root),
          "--root", hxruby_destination_root,
          "--package", hxruby_option(:package, "i18n"),
          "--class", hxruby_option(:class_name, "Texts"),
          "--paths", hxruby_option(:paths, "config/locales"),
        ]
        args += ["--locale", hxruby_option(:locale)] if hxruby_option(:locale)
        args += ["--gems", hxruby_option(:gems)] if hxruby_option(:gems)
        args << "--force" if hxruby_flag?(:force)
        hxruby_generate { HXRuby::Generators::Translations.run(args) }
      end
    end
  end
end
