# frozen_string_literal: true

require_relative "boot"

require "rails"
require "active_record/railtie"

# Smallest Rails application that owns `bin/rails db:*` for the migration
# adoption parity gate. It loads ActiveRecord only: the gate compares database
# behavior, not the rest of the framework.
module MigrationAdoptionParity
  class Application < Rails::Application
    config.load_defaults "#{Rails::VERSION::MAJOR}.#{Rails::VERSION::MINOR}"
    config.eager_load = false
    # The gate compares the schema file that Rails writes after each task.
    config.active_record.dump_schema_after_migration = true
  end
end
