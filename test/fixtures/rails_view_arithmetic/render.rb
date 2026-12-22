# frozen_string_literal: true

# Renders the rails_view_arithmetic output in a real Rails application.
#
#   ruby render.rb <output-dir>
#
# <output-dir>/oracle.json holds the values of the same expressions from the
# Haxe interpreter. `scripts/ci/component-smoke.js` writes it and runs this file.
# The hxruby gem is not loaded: the generated initializer must load the helpers.

require "json"
require "logger"
require "rails"
require "action_controller/railtie"

OUTPUT = File.expand_path(ARGV.fetch(0))

class ViewArithmeticApp < Rails::Application
  config.root = OUTPUT
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "view-arithmetic"
  initializer("railshx.ignore_runtime", before: :set_autoload_paths) do
    Rails.autoloaders.main.ignore("#{OUTPUT}/app/lib/railshx/runtime")
  end
end

class ApplicationController < ActionController::Base; end

Rails.application.initialize!

def check(label, actual, expected)
  return if actual == expected

  abort "[components] view arithmetic, #{label}: expected #{expected.inspect}, got #{actual.inspect}"
end

def render(partial, locals)
  ApplicationController.renderer.render(partial: "arithmetic/#{partial}", locals: locals)
end

def text(html, id)
  html[%r{<i id="#{id}">(.*?)</i>}m, 1]
end

rows = JSON.parse(File.read(File.join(OUTPUT, "oracle.json")))
check("row count", rows.length, 20)
rows.each do |row|
  # JSON has no 2.0, so a whole Float local comes back as an Integer.
  locals = row.fetch("locals").to_h { |name, value| [name.to_sym, %w[rate price].include?(name) ? value.to_f : value] }
  who = locals.slice(:done, :open, :admin)

  html = render("values", locals)
  row.fetch("values").each { |id, expected| check("#{id} for #{who}", text(html, id), expected) }
  check("attribute for #{who}", html[/ title="([^"]*)"/, 1], row.fetch("title"))
  check("text attribute for #{who}", html[/ data-share="([^"]*)"/, 1], row.fetch("share"))
  done = locals.fetch(:done)
  helpers = ActionController::Base.helpers
  check("delimiter for #{who}", html.include?(helpers.number_with_delimiter(done * 500)), true)
  check("currency for #{who}", html.include?(helpers.number_to_currency(done / 2.0)), true)
  check("percentage for #{who}", html.include?(helpers.number_to_percentage(done * 12.5, precision: 1)), true)
  # A quotient that a partial receives is a Float, and a Float local prints as Ruby does.
  check("partial for #{who}", html[%r{<em>(.*?)</em>}, 1], done.to_f.to_s)

  page = render("helpers", locals.merge(log: [""]))
  # The text of a helper is user text, so the page has it escaped.
  row.fetch("helpers").each { |id, expected| check("#{id} for #{who}", text(page, id), ERB::Util.html_escape(expected)) }
  check("live markup for #{who}", page.include?("<script>"), false)
  check("guard for #{who}", text(page, "guard"), row.fetch("guard") ? "busy" : nil)

  check("modulo for #{who}", render("modulo", locals)[%r{<p>(.*?)</p>}, 1], (done % 4).to_s)
end

# 1.x raised ZeroDivisionError here.
zero = rows.first.fetch("locals").transform_keys(&:to_sym).merge(total: 0, rate: 2.0, price: 1.0)
check("division by zero", text(render("values", zero), "quotient-local"), "infinity")

puts "[components] view arithmetic OK (Rails #{Rails.version})"
