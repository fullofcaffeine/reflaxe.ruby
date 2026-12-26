# frozen_string_literal: true

# Renders the form choices of this fixture in Rails and posts each form back.
#
#   ruby runtime.rb <output-dir>
#
# The snapshot owns the ERB. This script owns what only a running app shows: which
# choice is selected, that a label is escaped, and that the value of the chosen
# label reaches the column.
require "json"
require "logger"
require "rails"
require "action_controller/railtie"
require "active_record"
require "nokogiri"

OUTPUT = File.expand_path(ARGV.fetch(0))

class FormChoicesApp < Rails::Application
  config.root = OUTPUT
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "form-choices"
  config.hosts.clear
  config.action_controller.allow_forgery_protection = false
  config.autoload_paths << "#{OUTPUT}/app/lib/railshx/generated"
  initializer("railshx.ignore_runtime", before: :set_autoload_paths) do
    Rails.autoloaders.main.ignore("#{OUTPUT}/app/lib/railshx/runtime")
  end
end

class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end

class ApplicationController < ActionController::Base; end

class TripsController < ApplicationController
  def create
    trip = Trip.new(params.expect(trip: %i[city_id return_city_id pace rating size nights]))
    trip.save!
    render json: trip
  end
end

class RegionsController < ApplicationController
  def create
    region = Region.find(1)
    region.update!(params.expect(region: [:pace, :note, :size, { city_ids: [] }]).slice(:city_ids))
    render json: region.cities.order(:id).pluck(:id)
  end
end

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:regions) { |t| t.string :name }
  create_table(:cities) { |t| t.string :name; t.string :nickname; t.bigint :region_id }
  create_table(:trips) do |t|
    t.bigint :city_id
    t.bigint :return_city_id
    t.integer :pace, default: 0
    t.integer :rating
    t.string :size
    t.integer :nights
  end
end

Rails.application.initialize!
Rails.application.routes.draw do
  post "/trips", to: "trips#create"
  post "/regions", to: "regions#create"
  patch "/regions", to: "regions#create"
  patch "/trips", to: "trips#create"
end

andes = Region.create!(name: "Andes & more")
coast = Region.create!(name: "Coast")
quito = City.create!(name: "Quito", nickname: nil, region_id: andes.id)
lima = City.create!(name: "Lima <b>", nickname: "La Gris", region_id: coast.id)
cities = City.order(:id)

def check(label, actual, expected)
  raise "#{label}: got #{actual.inspect}, expected #{expected.inspect}" unless actual == expected

  puts "ok #{label}"
end

def form(partial, locals)
  html = ApplicationController.renderer.render(partial: partial, locals: locals)
  Nokogiri::HTML4.fragment(html).at_css("form")
end

def options(form, name)
  form.css("select[name='#{name}'] option").map { |option| [option.text, option["value"], option.key?("selected")] }
end

def radios(form, name)
  form.css("input[type=radio][name='#{name}']").map do |input|
    [form.at_css("label[for='#{input["id"]}']").text, input["value"], input.key?("checked")]
  end
end

# What a browser sends for the form, after a person picked the labels in `picks`.
def submitted(form, picks = {})
  pairs = []
  form.css("input[type=hidden]").each { |input| pairs << [input["name"], input["value"]] }
  form.css("select").each do |select|
    all = select.css("option")
    chosen = all.select { |option| option.key?("selected") }
    chosen = all.first(1) if chosen.empty? && !select.key?("multiple")
    chosen = all.select { |option| Array(picks[select["name"]]).include?(option.text) } if picks.key?(select["name"])
    chosen.each { |option| pairs << [select["name"], option["value"] || option.text] }
  end
  form.css("input[type=radio], input[type=checkbox]").each do |input|
    label = form.at_css("label[for='#{input["id"]}']").text
    picked = picks.key?(input["name"]) ? Array(picks[input["name"]]).include?(label) : input.key?("checked")
    pairs << [input["name"], input["value"]] if picked
  end
  URI.encode_www_form(pairs)
end

def post_back(form, picks = {})
  session = ActionDispatch::Integration::Session.new(Rails.application)
  session.post(form["action"], params: submitted(form, picks))
  raise "HTTP #{session.response.status}: #{session.response.body[0, 400]}" unless session.response.successful?

  JSON.parse(session.response.body)
end

sizes = %w[S XL]
blank = form("trips/form", trip: Trip.new, cities: cities, sizes: sizes)
check("prompt and rows", options(blank, "trip[city_id]"), [["Choose a city", "", false], ["Quito", "1", false], ["Lima <b>", "2", false]])
check("html attributes", %w[class required].map { |name| blank.at_css("select[name='trip[city_id]']")[name] }, %w[wide required])
check("a query in the view, a null label", options(blank, "trip[return_city_id]").map(&:first), ["No return", "", "La Gris"])
check("values of an enum", options(blank, "trip[pace]"), [["Slow", "slow", true], ["In between", "in_between", false], ["Fast", "fast", false]])
check("values of an Int enum", options(blank, "trip[rating]"), [["", "", false], ["Poor", "1", false], ["Very good", "5", false]])

saved = post_back(blank, "trip[city_id]" => "Lima <b>", "trip[pace]" => "In between", "trip[rating]" => "Very good", "trip[size]" => "XL", "trip[nights]" => "7")
check("the posted values", saved.except("id"), { "city_id" => lima.id, "return_city_id" => nil, "pace" => "in_between", "rating" => 5, "size" => "XL", "nights" => 7 })

trip = Trip.find(saved["id"])
again = form("trips/form", trip: trip, cities: cities, sizes: sizes)
chosen = %w[city_id pace rating size nights].map { |name| options(again, "trip[#{name}]").select(&:last).map(&:first) }
check("the stored values are selected", chosen, [["Lima <b>"], ["In between"], ["Very good"], ["XL"], ["7"]])

choices = [{ "label" => "Small", "value" => "S" }, { "label" => "Extra large", "value" => "XL" }]
details = form("trips/details", trip: trip, regions: Region.order(:id), cities: cities, sizes: choices)
groups = details.css("select[name='trip[city_id]'] optgroup").map { |group| [group["label"], group.css("option").map { |option| [option.text, option.key?("selected")] }] }
check("groups", groups, [["Andes & more", [["Quito", false]]], ["Coast", [["Lima <b>", true]]]])
check("radio buttons with a label function", radios(details, "trip[return_city_id]"), [["Quito ()", "1", false], ["Lima <b> (La Gris)", "2", false]])
check("radio buttons of an enum", radios(details, "trip[pace]"), [["Slow", "slow", false], ["In between", "in_between", true], ["Fast", "fast", false]])
check("class of each radio button", details.css("input.pace").length, 3)
check("a label function of an enum", options(details, "trip[rating]"), [["Rating *", "1", false], ["Rating *****", "5", true]])
check("a list from the controller", options(details, "trip[size]"), [["Small", "S", false], ["Extra large", "XL", true]])
saved = post_back(details, "trip[return_city_id]" => "Quito ()", "trip[pace]" => "Fast")
check("the posted radio buttons", saved.values_at("return_city_id", "pace"), [quito.id, "fast"])

inputs = form("trips/inputs", trip: trip)
hidden = inputs.css("input[type=hidden]").map { |input| input.to_h.slice("name", "value", "id", "data-role") }
check("hidden fields with other attributes", hidden.last(2), [
  { "name" => "trip[source]", "value" => "web", "id" => "trip-source", "data-role" => "source" },
  { "name" => "trip[note]", "value" => "plain" },
])

region = form("regions/form", region: coast, cities: cities)
checked = region.css("input[type=checkbox]").map { |input| [input["value"], input.key?("checked")] }
check("check boxes", checked, [["1", false], ["2", true]])
check("the posted check boxes", post_back(region, "region[city_ids][]" => ["Quito!", "Lima <b>!"]), [1, 2])
check("no check box", post_back(region, "region[city_ids][]" => []), [])
andes.update!(city_ids: [1])

def andes.note = 2
def andes.pace = "fast"
def andes.size = nil
def andes.nights = 7
def andes.open = false
list = form("regions/list", region: andes, regions: Region.order(:id), cities: cities)
check("a select of more than one value", options(list, "region[city_ids][]"), [["QUITO", "1", true], ["LIMA <B>", "2", false]])
check("methods of an enum", options(list, "region[pace]"), [["Take your time", "slow", false], ["Hurry", "fast", true]])
check("checked radio button", radios(list, "region[size]"), [["Small", "S", false], ["Large <L>", "L", true]])
check("a named list of numbers", options(list, "region[nights]"), [["Weekend", "2", false], ["Week", "7", true]])
check("a named list of Bool", options(list, "region[open]"), [["Yes", "true", false], ["No", "false", true]])
check("the posted list", post_back(list, "region[city_ids][]" => ["QUITO", "LIMA <B>"]), [1, 2])
