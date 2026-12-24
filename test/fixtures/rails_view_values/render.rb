# frozen_string_literal: true

# Renders the rails_view_values output in a real Rails application.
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
ORACLE = JSON.parse(File.read(File.join(OUTPUT, "oracle.json")))

class ViewValuesApp < Rails::Application
  config.root = OUTPUT
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "view-values"
  config.autoload_paths << "#{OUTPUT}/app/lib/railshx/generated"
  initializer("railshx.ignore_runtime", before: :set_autoload_paths) do
    Rails.autoloaders.main.ignore("#{OUTPUT}/app/lib/railshx/runtime")
  end
end

class ApplicationController < ActionController::Base; end

Rails.application.initialize!

def check(label, actual, expected)
  return if actual == expected

  abort "[components] view values, #{label}: expected #{expected.inspect}, got #{actual.inspect}"
end

# The locals of each render are new objects, because `helpers` changes them.
def render(partial, extra = {})
  item = { "v" => 1 }
  locals = {
    count: 3, other: 4, rate: 1.0, open: true, csv: +"x,y,,", empty: +"", tags: %w[a b c], prices: [1.0, 2.5],
    item: item, same_item: item, copied_item: item.dup, any: 3, any_text: "hello", any_list: [1, 2]
  }
  ApplicationController.renderer.render(partial: "values/#{partial}", locals: locals.merge(extra))
end

# The oracle text is escaped here, so an unescaped value in the view fails.
def check_texts(view, html, expected)
  elements = html.scan(%r{<i id="([\w-]+)">(.*?)</i>}m).to_h
  expected.each { |id, text| check("#{view} #{id}", elements[id], ERB::Util.html_escape(text).to_s) }
  check("#{view} ids", elements.keys - expected.keys, [])
end

html = render("values")
check_texts("values", html, ORACLE.fetch("values"))
check("object in an attribute", html[/ title="([^"]*)"/, 1], "&lt;5 cents&gt;")
check("date in an attribute", html[/ data-date="([^"]*)"/, 1], "on 2026-01-02 00:00:00")
check("null object", html[%r{<b id="no-price">(.*?)</b>}, 1], "")
check("flash in a nested ternary", html[%r{<b id="flash">(.*?)</b>}, 1], "notice")

# A structure-typed local can be a Rails model: two copies of one record are equal.
record = Struct.new(:v)
html = render("values", item: record.new(1), same_item: record.new(1), copied_item: record.new(2))
check("two copies of a record", html[%r{<i id="same-item">(.*?)</i>}, 1], "true")
check("two records", html[%r{<i id="copied-item">(.*?)</i>}, 1], "false")

html = render("labels")
labels = html.scan(%r{<a href="/(\w)">(.*?)</a>}m).to_h
check("labels", labels, {
  "a" => "3 4", "b" => "3 4", "c" => "3", "d" => "34", "e" => "3 of 4", "f" => "3 <b>4</b>", "g" => "x,y,,  &lt;b&gt;"
})
check("mail label", html[%r{<a href="mailto:[^"]*">(.*?)</a>}, 1], "3 4")
check("phone label", html[%r{<a href="tel:1">(.*?)</a>}, 1], "3 4")
check("sms label", html[%r{<a href="sms:1;?">(.*?)</a>}, 1], "3 4")
check("button label", html[%r{<button name="button" type="submit">(.*?)</button>}, 1], "3 4")
check("text area", html[%r{<textarea [^>]*>\s*(.*?)</textarea>}m, 1], "3 4")
check("field label", html[%r{<label[^>]*>(.*?)</label>}, 1], "3 4")
check("submit labels", html.scan(/ value="([^"]*)"/).flatten.count("3 4") + html.scan(%r{<button[^>]*>3 4</button>}).length, 4)

html = render("helpers")
check_texts("helpers", html, ORACLE.fetch("helpers"))
check("markup helper", html[%r{<u id="markup">(.*?)</u>}m, 1], "<b>2!,2!</b>")
check("after the markup helper", html[%r{<u id="markup-after">(.*?)</u>}, 1], "2")
check("nested markup helper", html[%r{<u id="markup-nested"><u>(.*?)</u>}, 1], "m,m")

html = render("defaults", size: 6, none: nil, some: 2, title: nil, counts: [1, nil, 4, nil, 9])
check_texts("defaults", html, ORACLE.fetch("defaults"))
check("default in an attribute", html[/ title="([^"]*)"/, 1], "L5")
check("defaults of a markup helper", html[%r{<u id="markup">(.*?)</u>}m, 1], "<b>7</b><b>7</b><b>7</b><b>2</b><b>4</b>")

# `whole`, `two`, and `weights` are Float in Haxe and hold Ruby Integers.
html = render("same", whole: 7, two: 2, weights: [7], tags: %w[a b c d], before: -1, last: 3, low: "a", none: nil)
check_texts("same", html, ORACLE.fetch("same"))
check("a call in a markup helper", html[%r{<u id="calls-markup">\s*(.*?)\s*</u>}m, 1], "<b>m6m6</b>")
check("null at each level", html.scan(%r{<b id="null[^"]*">(.*?)</b>}).flatten, ["&lt;&gt;"] * 3)

state = ORACLE.fetch("state")
html = render("state")
check("state in an attribute", html[/ title="([^"]*)"/, 1], state.delete("title"))
check("state in a loop", html.scan(%r{<b>(.*?)</b>}).flatten.join(" "), state.delete("loop"))
check_texts("state", html, state)

puts "[components] view values OK (Rails #{Rails.version})"
