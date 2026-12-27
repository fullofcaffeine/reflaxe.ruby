# frozen_string_literal: true

require_relative "tasks"

if defined?(Rails::Railtie)
  module HXRuby
    class Railtie < Rails::Railtie
      rake_tasks do
        HXRuby::Tasks.install
      end

      # Haxe lines in the error page, the log and failed tests: see ErrorPositions.
      initializer "hxruby.error_positions" do |app|
        if Rails.env.development? || Rails.env.test?
          require_relative "error_positions"
          HXRuby::ErrorPositions.install(root: app.root, cleaner: Rails.backtrace_cleaner)
        end
      end
    end
  end
end
