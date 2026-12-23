# frozen_string_literal: true

# Renders the rails_view_inline_values output in a real Rails application.
#
#   ruby render.rb <output-dir>
#
# <output-dir>/oracle.json holds the values of the same expressions from the
# Haxe interpreter. `scripts/ci/component-smoke.js` writes it and runs this file.

require "json"
require "logger"
require "rails"
require "action_controller/railtie"

OUTPUT = File.expand_path(ARGV.fetch(0))
ORACLE = JSON.parse(File.read(File.join(OUTPUT, "oracle.json")))

class InlineValuesApp < Rails::Application
  config.root = OUTPUT
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "inline-values"
  config.autoload_paths << "#{OUTPUT}/app/lib/railshx/generated"
  initializer("railshx.ignore_runtime", before: :set_autoload_paths) do
    Rails.autoloaders.main.ignore("#{OUTPUT}/app/lib/railshx/runtime")
  end
end

class ApplicationController < ActionController::Base; end

Rails.application.initialize!

def check(label, actual, expected)
  return if actual == expected

  abort "[components] inline values, #{label}: expected #{expected.inspect}, got #{actual.inspect}"
end

LOCALS = {
  website: "a.b", count: 3, open: true, color: Shop::Color.red, item: { "sub" => { "name" => "deep" } }, tags: %w[p q]
}.freeze

def render(partial)
  ApplicationController.renderer.render(partial: "inline/#{partial}", locals: LOCALS)
end

# The oracle text is escaped here, so an unescaped value in the view fails.
def check_texts(view, html)
  elements = html.scan(%r{<i id="([\w-]+)">(.*?)</i>}m).to_h
  ORACLE.fetch(view).each { |id, text| check("#{view} #{id}", elements[id], ERB::Util.html_escape(text).to_s) }
  check("#{view} ids", elements.keys - ORACLE.fetch(view).keys, [])
end

html = render("functions")
check_texts("functions", html)
check("function in an attribute", html[/ title="([^"]*)"/, 1], "a.b,a.b")
check("functions in a loop", html.scan(%r{<b>(.*?)</b>}).flatten, ["p!a.b,a.b", "q!a.b,a.b"])

html = render("enums")
check_texts("enums", html)
check("enum in an attribute", html[/ title="([^"]*)"/, 1], "Rgb(1,2,3)")

puts "[components] inline values OK (Rails #{Rails.version})"
