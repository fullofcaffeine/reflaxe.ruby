# frozen_string_literal: true

# Renders one generated view of `url_origin_src` and prints its URLs as JSON.
#
# Usage: ruby render_url_origin.rb TEMPLATE VALUE [VALUE...]
#
# The output is one list for each VALUE, with the id, the expected host, and
# the URL text of each element. The smoke test resolves the URLs with the URL
# parser of Node, which follows the browser standard. The route helpers return
# what Rails returns for the routes of `views.OriginRoutes`.

require "cgi"
require "erb"
require "json"

class UrlOriginContext
  attr_reader :value

  def initialize(value)
    @value = value
  end

  def theme = value
  def rel = "stylesheet"
  def archived = false
  def port = 3000
  def names = ["<Ada>"]
  def root_path = "/"
  def home_url = "https://app.test/"
  def todos_path = "/todos"
  def todo_path(id) = "/todos/#{id}"
  def notes_path = "/notes"
  # A path that starts with an optional segment takes its arguments by name.
  def entry_path(id:) = "/entries/#{CGI.escape(id.to_s)}"
  # Rails does not escape a glob.
  def page_path(page) = "/#{page}"
  def page_url(page) = "https://app.test/#{page}"

  def template_binding = binding
end

template, *values = ARGV
source = File.read(template)
rendered = values.map do |value|
  # The generated ERB escapes nothing itself; Rails does. Escape as Rails does.
  escaped = source.gsub(/="<%= (.*?) %>"/m) { "=\"<%= CGI.escapeHTML((#{Regexp.last_match(1)}).to_s) %>\"" }
  html = ERB.new(escaped, trim_mode: "-").result(UrlOriginContext.new(value).template_binding)
  abort "the arrow block of H.each did not render" if html.include?("<b") && !html.include?("<b><Ada></b>")

  html.scan(/<(a|img|link|iframe|turbo-frame|meta)\s([^>]*)>/).filter_map do |tag, attributes|
    read = lambda do |name|
      found = attributes[/(?:\A|\s)#{name}="([^"]*)"/, 1]
      found && CGI.unescapeHTML(found)
    end
    url = read.call(tag == "meta" ? "content" : (%w[a link].include?(tag) ? "href" : "src"))
    # What a browser reads from `<meta http-equiv="refresh" content>`.
    url = url[/\A\s*[\d.]+\s*[;,]?\s*(?:url\s*=\s*)?(.+)\z/im, 1] if tag == "meta" && read.call("http-equiv")
    {id: read.call("id"), expected: read.call("data-expected-host"), url: url} if url
  end
end
puts JSON.generate(rendered)
