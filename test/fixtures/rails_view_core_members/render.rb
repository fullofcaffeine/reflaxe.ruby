# frozen_string_literal: true

# Renders the rails_view_core_members output in a real Rails application.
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

class ViewCoreMembersApp < Rails::Application
  config.root = OUTPUT
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "view-core-members"
  initializer("railshx.ignore_runtime", before: :set_autoload_paths) do
    Rails.autoloaders.main.ignore("#{OUTPUT}/app/lib/railshx/runtime")
  end
end

class ApplicationController < ActionController::Base; end

abort "[components] HXRuby must come from the application, not from the gem" if defined?(HXRuby)
Rails.application.initialize!

def check(label, actual, expected)
  return if actual == expected

  abort "[components] view core members, #{label}: expected #{expected.inspect}, got #{actual.inspect}"
end

def locals
  ORACLE.fetch("locals").transform_keys(&:to_sym).transform_values(&:dup)
end

def render(partial, values)
  ApplicationController.render(partial: "members/#{partial}", locals: values)
end

# The oracle text is escaped here, so an unescaped value in the view fails.
def check_texts(view, html, expected)
  elements = html.scan(%r{<(p|i|em) id="([\w-]+)">(.*?)</\1>}m).to_h { |_, id, text| [id, text] }
  expected.each do |id, text|
    check("#{view} #{id}", elements[id], text && ERB::Util.html_escape(text).to_s)
  end
  check("#{view} ids", elements.keys - expected.keys, [])
end

strings = ORACLE.fetch("strings")
title = strings.delete("title")
html = render("strings", locals)
check_texts("strings", html, strings)
check("attribute", html[/<b title="([^"]*)">attribute/, 1], ERB::Util.html_escape(title).to_s)

arrays = ORACLE.fetch("arrays")
items = arrays.delete("items")
values = locals
html = render("arrays", values)
check_texts("arrays", html, arrays)
check("loop items", html.scan(%r{<li>(.*?)</li>}).flatten.join(" "), items)
check("the locals are not changed", values, locals)

check("direct members", render("direct", locals).scan(%r{<p>(.*?)</p>}).flatten, ["héllo-Wörld", "2", "4"])

# Part of an html_safe text is not safe: an entity can be cut in two, or its
# case changed. Rails drops the mark for its own String methods, and the
# helpers return a plain String.
safe = locals.merge(html: "<b>&amp;</b>".html_safe)
html = render("strings", safe)
check("html_safe receiver", html.scan(%r{<p id="(escaped[\w-]*)">(.*?)</p>}).to_h, {
  "escaped" => "&lt;B&gt;&amp;AMP;&lt;/B&gt;",
  "escaped-part" => "&lt;b&gt;&amp;",
  "escaped-char" => "&lt;",
  "escaped-same" => "&lt;b&gt;&amp;amp;&lt;/b&gt;",
})

# A null receiver fails, as in ordinary code and on the interpreter.
failure = begin
  render("strings", locals.merge(name: nil))
rescue ActionView::Template::Error => error
  [error.cause.class, error.cause.name]
end
check("null receiver", failure, [NoMethodError, :upcase])

puts "[components] view core members OK (Rails #{Rails.version})"
