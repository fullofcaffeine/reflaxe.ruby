# The Rails-owned part of the example: an application without a database.
require "logger"
require "rails"
require "action_controller/railtie"
require "action_view/railtie"
require "action_cable/engine"
require "propshaft"
require "importmap-rails"

class RoomApp < Rails::Application
  config.root = File.expand_path("..", __dir__)
  config.eager_load = false
  config.secret_key_base = "action-cable-browser-example"
  config.logger = Logger.new($stdout)
  config.assets.paths << root.join("app/javascript")
  config.autoload_paths << root.join("app/lib/railshx/generated")
  # The test chooses a free port, so the origin is not known here.
  config.action_cable.disable_request_forgery_protection = true
  initializer("railshx.ignore_runtime", before: :set_autoload_paths) do
    Rails.autoloaders.main.ignore(root.join("app/lib/railshx/runtime"))
  end
end
