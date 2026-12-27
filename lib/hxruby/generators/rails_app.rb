# frozen_string_literal: true

module HXRuby
  module Generators
    # What the generators read from the Rails app that they write into.
    module RailsApp
      # The version of releases that did not read the app. A directory that is no
      # Rails app gets it.
      DEFAULT_MIGRATION_VERSION = "7.1"
      LOCKED_ACTIVE_RECORD = /^ {4}activerecord \((\d+\.\d+)[^)]*\)$/

      module_function

      # The version in `ActiveRecord::Migration[...]`: the one of the installed
      # Rails, as in the migrations of Rails itself. A Rake task and the plain
      # scripts do not load ActiveRecord, so they read Gemfile.lock.
      def migration_version(root)
        locked = File.join(root, "Gemfile.lock")
        version = File.read(locked)[LOCKED_ACTIVE_RECORD, 1] if File.file?(locked)
        version || loaded_migration_version || DEFAULT_MIGRATION_VERSION
      end

      def loaded_migration_version
        ActiveRecord::VERSION::STRING[/\A\d+\.\d+/] if defined?(ActiveRecord::VERSION)
      end

      # An app from `rails new --api` has no views, flash or cookies.
      def api_only?(root)
        path = File.join(root, "config", "application.rb")
        File.file?(path) && File.read(path).match?(/^\s*config\.api_only\s*=\s*true\b/)
      end
    end
  end
end
