# frozen_string_literal: true

# Boots a real Rails application on the output of rails_constant_names and uses
# each type whose Ruby constant Zeitwerk cannot derive from the file name.
#
#   ruby verify.rb <output-dir> eager|autoload

require "logger"
require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "active_job/railtie"

class ApplicationController < ActionController::Base; end

class ConstantNamesApp < Rails::Application
  config.root = File.expand_path(ARGV.fetch(0))
  config.eager_load = ARGV.fetch(1) == "eager"
  config.logger = Logger.new(nil)
  config.secret_key_base = "rails-constant-names"
  config.hosts.clear if config.respond_to?(:hosts)
  config.autoload_paths << root.join("app/lib/railshx/generated").to_s
  config.eager_load_paths << root.join("app/lib/railshx/generated").to_s
  initializer "railshx.ignore_runtime", before: :set_autoload_paths do
    Rails.autoloaders.main.ignore(Rails.root.join("app/lib/railshx/runtime"))
  end
end

Rails.application.initialize!

def check(label, actual, expected)
  return if actual == expected

  abort "[rails-constant-names] #{label}: expected #{expected.inspect}, got #{actual.inspect}"
end

Main.main
check("handwritten file with the same base name", Billing::Signal.name, "Billing::Signal")
check("Ruby's Signal", Signal.list.key?("INT"), true)
check("job", Interrupt_.new.class.superclass, ActiveJob::Base)
check("controller in a reserved package", Signal_::ReportsController.name, "Signal_::ReportsController")

ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:processes) { |table| table.string :title }
  create_table(:steps) { |table| table.integer :process_id }
end
process = Process_.create!(title: "build")
step = process.steps.create!
check("belongs_to", Process_::Step.find(step.id).process, process)
check("param key", Process_.model_name.param_key, "process")
check("nested param key", Process_::Step.model_name.param_key, "process_step")
check("route key", Process_.model_name.route_key, "processes")

status, _headers, body = Rails.application.call(Rack::MockRequest.env_for("/signals"))
text = +""
body.each { |part| text << part }
check("response", [status, text], [200, "signal 4"])
