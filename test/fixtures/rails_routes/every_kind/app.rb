# frozen_string_literal: true

# A Rails application with every kind of route, for test:routes-generator.
#
#   ruby app.rb table              prints the table of `rails routes`
#   ruby app.rb helpers DIRECTORY  calls the helpers of the compiled Main.hx
#
# The second form prints what each helper returns, without and with
# `default_url_options`: a helper that takes its arguments by position can
# raise in the second case.
ENV["COLUMNS"] = "400"
require "rails"
require "action_controller/railtie"
require "active_model/railtie"
require "action_dispatch/routing/inspector"

module Blorgh
  class Engine < ::Rails::Engine
    isolate_namespace Blorgh
  end
end

class RoutesFixture < Rails::Application
  config.root = __dir__
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "x" * 40
end

class Basket
  extend ActiveModel::Naming
  include ActiveModel::Conversion
end

class AdminOnly
  def self.matches?(_request) = true
end

# The engine is not reloaded, so its routes are drawn once, before the ones of the application.
RoutesFixture.initialize!
Blorgh::Engine.routes.draw do
  get "/list(/:kind)", to: "posts#index", as: :list
  root to: "posts#root"
end
Rails.application.routes_reloader.execute_unless_loaded

case ARGV.first
when "table"
  inspector = ActionDispatch::Routing::RoutesInspector.new(Rails.application.routes.routes)
  puts inspector.format(ActionDispatch::Routing::ConsoleFormatter::Sheet.new)
when "helpers"
  $LOAD_PATH.unshift(File.join(ARGV.fetch(1), "app/lib/railshx/generated"))
  load "main.rb"
  Main.singleton_class.include(Rails.application.routes.url_helpers)
  [{}, { theme: "dark" }].each do |defaults|
    Main.define_singleton_method(:default_url_options) { defaults }
    puts "default_url_options #{JSON.generate(defaults)}", Main.paths
    puts begin
      Main.middle_segments
    rescue ActionController::UrlGenerationError
      "middle_segments: UrlGenerationError"
    end
  end
  Main.define_singleton_method(:default_url_options) { { host: "app.test" } }
  puts Main.url
end
