# frozen_string_literal: true

# Renders the rails_structure_locals output in a real Rails application.
#
#   ruby render.rb <output-dir> default       views get objects, and one Hash that must fail
#   ruby render.rb <output-dir> string_keys   every render passes an object literal
#
# `scripts/ci/component-smoke.js` runs both modes.

require "logger"
require "rails"
require "action_controller/railtie"
require "action_mailer/railtie"

# Ruby 4.0 has no default `ostruct`, and an application need not bundle it.
OSTRUCT = begin
  require "ostruct"
  true
rescue LoadError
  false
end

OUTPUT = File.expand_path(ARGV.fetch(0))
MODE = ARGV.fetch(1)

class StructureLocalsApp < Rails::Application
  config.root = OUTPUT
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "structure-locals"
  config.hosts.clear
  config.action_dispatch.show_exceptions = :none
  config.action_mailer.delivery_method = :test
  config.autoload_paths << "#{OUTPUT}/app/lib/railshx/generated"
  initializer("railshx.ignore_runtime", before: :set_autoload_paths) do
    Rails.autoloaders.main.ignore("#{OUTPUT}/app/lib/railshx/runtime")
  end
end

class ApplicationController < ActionController::Base; end

Rails.application.initialize!

def check(label, actual, expected)
  return if actual == expected

  abort "[components] #{label}: expected #{expected.inspect}, got #{actual.inspect}"
end

def render(partial, locals = {})
  ApplicationController.render(partial: "trips/#{partial}", locals: locals).gsub(/>\s+</, "><").strip
end

TRIP_HTML = '<section title="Lima"><h2>Lima</h2><p>Last</p><b>City: Lima</b><i>Lima</i><li>Main</li></section>'

# A Ruby object with plain readers: it has no `[]`, so only a method call reads it.
class PlainTrip
  attr_reader :route_city, :route_stops, :route_end

  def initialize
    stop = Struct.new(:stop_street)
    @route_city = "Lima"
    @route_stops = [stop.new("Main")]
    @route_end = stop.new("Last")
  end
end

check("Haxe object", render("traveler", person: Support::TripSources.traveler), "<p>Ada</p>")

case MODE
when "default"
  stop = Struct.new(:stop_street)
  trip = Struct.new(:route_city, :route_stops, :route_end).new("Lima", [stop.new("Main")], stop.new("Last"))
  check("Ruby Struct", render("trip", trip: trip), TRIP_HTML)
  if OSTRUCT
    check("OpenStruct", render("trip", trip: OpenStruct.new(route_city: "Lima", route_stops: trip.route_stops, route_end: trip.route_end)), TRIP_HTML)
  else
    puts "[components] OpenStruct render skipped: this bundle has no ostruct"
  end
  check("plain Ruby object", render("trip", trip: PlainTrip.new), TRIP_HTML)
  # The compiler cannot see that this value is a Hash. The define reads it.
  failure = begin
    render("trip", trip: Support::TripSources.trip)
  rescue ActionView::Template::Error => error
    [error.cause.class, error.cause.name, error.cause.receiver.class]
  end
  check("Hash from a function", failure, [NoMethodError, :route_city, Hash])
when "string_keys"
  check("Hash from a function", render("trip", trip: Support::TripSources.trip), TRIP_HTML)
  check("partial, component and uncertain reads", render("literal_parent"), "<div>#{TRIP_HTML}<p>Quito: open</p><p>to Cusco</p></div>")
  Rails.application.routes.draw { get "/trip" => "trips#show" }
  check("controller render", Rack::MockRequest.new(Rails.application).get("/trip").body.strip, "<h1>Trip to Lima</h1>")
  check("mail render", TripMailer.itinerary.message.body.to_s.include?("<h1>Trip to Lima</h1>"), true)
else
  abort "[components] unknown mode #{MODE}"
end

puts "[components] structure locals OK (Rails #{Rails.version}, #{MODE})"
