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

module HXRubyTodoapp
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
    config.autoload_paths << Rails.root.join("app/lib")
    config.eager_load_paths << Rails.root.join("app/lib")
    config.assets.paths << Rails.root.join("app/javascript")
    config.action_controller.allow_forgery_protection = false

    initializer "railshx.ignore_runtime", before: :set_autoload_paths do
      Rails.autoloaders.main.ignore(Rails.root.join("app/lib/railshx/runtime"))
    end
  end
end
