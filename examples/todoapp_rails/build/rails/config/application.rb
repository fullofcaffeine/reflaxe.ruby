require "rails"
require "active_record/railtie"
require "action_dispatch/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "active_job/railtie"
require "action_mailer/railtie"
require "action_cable/engine"
require "propshaft"
require "importmap-rails"
require "turbo-rails"
require "devise"
require "devise/orm/active_record"

# An installed app has `gem "hxruby"` in its Gemfile. This app uses the checkout
# around it. The gem adds the Haxe line to errors in development and in tests.
hxruby_checkout = File.expand_path("../../../../../lib", __dir__)
if File.file?(File.join(hxruby_checkout, "hxruby.rb"))
  $LOAD_PATH.unshift(hxruby_checkout)
  require "hxruby"
end

module HXRubyTodoapp
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
    config.assets.paths << Rails.root.join("app/javascript")
    config.action_controller.allow_forgery_protection = false
  end
end
