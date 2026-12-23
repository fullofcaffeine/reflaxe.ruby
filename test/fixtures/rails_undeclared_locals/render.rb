# frozen_string_literal: true

# Runs the generated actions of rails_undeclared_locals in a real Rails
# application: an undeclared local has no effect, and a layout can read the
# locals of the render.
#
#   ruby render.rb <output-dir>

require "logger"
require "rails"
require "action_controller/railtie"

OUTPUT = File.expand_path(ARGV.fetch(0))

class UndeclaredLocalsApp < Rails::Application
  config.root = OUTPUT
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "undeclared-locals"
end

class ApplicationController < ActionController::Base; end

Rails.application.initialize!

page = "<p>a</p>\n"
framed = "<main title=\"t\">#{page}</main>\n"
{
  exact: page, extra: page, with_layout: framed, layout_extra: framed, with_status: framed,
  empty: "<p>empty</p>\n", empty_extra: "<p>empty</p>\n", named: page
}.each do |action, expected|
  body = PagesController.action(action).call(Rack::MockRequest.env_for("/"))[2].each.to_a.join
  next if body == expected

  abort "[components] undeclared locals, #{action}: expected #{expected.inspect}, got #{body.inspect}"
end

puts "[components] undeclared locals OK (Rails #{Rails.version})"
