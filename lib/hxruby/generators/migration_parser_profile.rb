# frozen_string_literal: true

module HXRuby
  module Generators
    # Defines the exact parser toolchain and admitted migration catalog.
    #
    # Prism makes security-sensitive source-admission decisions. Its exact
    # version is therefore a compiler pin, not an ordinary compatibility range.
    #
    # The pin applies only when the parser runs. The hxruby gem does not declare
    # prism as a dependency, because an exact pin there would stop unrelated
    # applications from bundling hxruby. An application that uses migration
    # adoption adds PRISM_GEMFILE_LINE to its own Gemfile.
    module MigrationParserProfile
      PRISM_VERSION = "1.9.0"
      PRISM_GEMFILE_LINE = %(gem "prism", "#{PRISM_VERSION}", group: :development)
      PRISM_INSTALL_HINT =
        "hxruby does not install prism. Add `#{PRISM_GEMFILE_LINE}` to the application Gemfile " \
          "and run `bundle install`, or run `gem install prism --version #{PRISM_VERSION}` outside Bundler."
      RUBY_SYNTAX_VERSION = "3.3"
      PARSER_IDENTITY = "railshx-migration-prism-v1"
      CATALOG_IDENTITY = "railshx-migration-catalog-v1"
      COMPATIBILITY_PROFILE = "ActiveRecord::Migration[7.1]"
    end
  end
end
