# frozen_string_literal: true

# Renders the rails_view_raw_text output in a real Rails application.
#
#   ruby render.rb <output-dir>
#
# <output-dir>/oracle.json holds the texts from the Haxe interpreter.
# `scripts/ci/component-smoke.js` writes it and runs this file. A text that
# became Ruby would call `boom`, which no view has, so the render would fail.

require "cgi"
require "json"
require "logger"
require "rails"
require "action_controller/railtie"

OUTPUT = File.expand_path(ARGV.fetch(0))
ORACLE = JSON.parse(File.read(File.join(OUTPUT, "oracle.json")))

class RawTextApp < Rails::Application
  config.root = OUTPUT
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "raw-text"
end

class ApplicationController < ActionController::Base; end

Rails.application.initialize!

def check(label, actual, expected)
  return if actual == expected

  abort "[components] raw text, #{label}: expected #{expected.inspect}, got #{actual.inspect}"
end

# A hostile value: it must stay text, also after an unclosed `<%` in a style.
NOTE = "%> <%= boom %> </style><script>"

def elements(partial)
  html = ApplicationController.renderer.render(partial: "raw/#{partial}", locals: { open: true, note: NOTE })
  html.scan(%r{<(\w+) id="([\w -]+)">(.*?)</\1>}m)
end

# The browser decodes character references only outside the raw-text elements.
def shown(tag, body)
  %w[script style xmp].include?(tag.downcase) ? body : CGI.unescapeHTML(body)
end

markup = elements("markup").to_h { |tag, id, body| [id, shown(tag, body)] }
check("markup", markup, {
  "tag" => 'var t = "<%= boom %>";',
  "less" => "if (1 < 2 && 1 <= 2) t = 1 << 2 > 3;",
  "open" => 'var o = "<%";',
  "after-open" => NOTE,
  "style" => 'b::after { content: "<%# boom %>"; } a > b {}',
  "upper" => 'var u = "<% boom %>";',
  "nested" => 'a < b; "<%"; "<% boom %>";"<% boom %>";',
  "helper" => 'var f = "<% boom %>";',
  "text" => "1 < 2 <% boom %>"
})

nodes = elements("nodes")
check("number of nodes", nodes.length, 17)
nodes.each do |tag, id, body|
  check("<#{tag}> #{id}", shown(tag, body), id == "note" ? NOTE : id.split.map { |name| ORACLE.fetch(name) }.join)
end

puts "[components] raw text OK (Rails #{Rails.version})"
