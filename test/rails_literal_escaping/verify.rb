# frozen_string_literal: true

# Ruby-level proof for the RailsHx literal-escaping contract.
#
# Usage: ruby verify.rb GENERATED_APP_DIR EXPECTED_JSON
#
# The snapshots show what the compiler prints. This script proves what Ruby does
# with it: it renders the generated ERB and evaluates the generated migration,
# routes, model and test files against small recording stubs, then compares
# every string and regex that Ruby produced with the Haxe source text in
# expected.json. A value that differs means Ruby interpreted part of a Haxe
# literal.
#
# No Rails is needed. Erubi (the engine that Rails uses) is checked when the gem
# is installed; set REQUIRE_ERUBI=1 to make a missing gem a failure.

require "cgi"
require "erb"
require "json"
require "tmpdir"

app_dir = ARGV.fetch(0)
EXPECTED = JSON.parse(File.read(ARGV.fetch(1))).freeze
NAME_LOCAL = "<Ada & \"Bob\">"
$failures = []

def check(label, expected, actual)
  return if expected == actual

  $failures << "#{label}\n    expected: #{expected.inspect}\n    actual:   #{actual.inspect}"
end

# Ruby keeps the `\` of `\#` in Regexp#source, so an expected regex source in
# expected.json is the Haxe pattern with `\` before each `#` that would start
# interpolation (plus the `\A`/`\z` anchors that RailsHx writes for validation
# regexes). Matching the literal Haxe text proves that `\#` still matches `#`.
def check_regex(label, expected_source, literal_text, regex)
  check("#{label} regex source", expected_source, regex.is_a?(Regexp) ? regex.source : regex)
  check("#{label} regex matches the literal Haxe text", true, regex.is_a?(Regexp) && regex.match?(literal_text))
end

# Any shell command that a literal starts is recorded here. The list must stay empty.
SHELL_CALLS = []

# Backticks in every generated file (template, routes block, model class body,
# migration, test) call this method, so a shell command is recorded, not run.
module Kernel
  def `(command)
    SHELL_CALLS << command
    "SHELL_RAN"
  end
end

# Loads a generated Ruby file whose `require` lines name libraries that this
# script stubs. Each name in `stubs` becomes an empty file on the load path.
def load_with_stub_requires(path, *stubs)
  Dir.mktmpdir("railshx-literal-escaping") do |stub_dir|
    stubs.each { |name| File.write(File.join(stub_dir, "#{name}.rb"), "") }
    $LOAD_PATH.unshift(stub_dir)
    begin
      load path
    ensure
      $LOAD_PATH.delete(stub_dir)
    end
  end
end

# The object whose binding renders the template. `@secret` makes an
# interpolated instance variable visible instead of silent.
class RenderContext
  def initialize(escape_output)
    @secret = "LEAKED_IVAR"
    @escape_output = escape_output
  end

  # Rails escapes helper arguments. This stand-in does the same so the helper
  # output can be compared with the Haxe text after HTML decoding.
  def link_to(text, url, title:)
    html = "<a href=\"#{CGI.escapeHTML(url)}\" title=\"#{CGI.escapeHTML(title)}\">#{CGI.escapeHTML(text)}</a>"
    @escape_output ? SafeHtml.new(html) : html
  end

  def render_binding(name)
    binding
  end
end

# Marks helper output as already escaped, like ActiveSupport::SafeBuffer.
class SafeHtml < String
end

def element_text(html, id)
  match = html.match(%r{<p id="#{Regexp.escape(id)}">(.*?)</p>}m)
  match && match[1]
end

def attribute_value(html, tag, name)
  match = html.match(/<#{Regexp.escape(tag)}\b[^>]*?\s#{Regexp.escape(name)}="([^"]*)"/m)
  match && CGI.unescapeHTML(match[1])
end

def check_rendered(engine, html, escapes_output)
  text = lambda do |id|
    raw = element_text(html, id)
    raw && escapes_output ? CGI.unescapeHTML(raw) : raw
  end
  name = NAME_LOCAL
  check("#{engine}: #interpolation text", EXPECTED["interpolation"], text.call("interpolation"))
  check("#{engine}: #erb-close text", EXPECTED["erbClose"], text.call("erb-close"))
  check("#{engine}: #control text", EXPECTED["control"], text.call("control"))
  check("#{engine}: #concat text", EXPECTED["concatPrefix"] + name + EXPECTED["concatSuffix"], text.call("concat"))
  check("#{engine}: #inline text", EXPECTED["inline"], text.call("inline"))
  check("#{engine}: #static-text markup", EXPECTED["staticText"], element_text(html, "static-text"))
  check("#{engine}: section[title]", EXPECTED["attribute"], attribute_value(html, "section", "title"))
  check("#{engine}: section[data-interp]", EXPECTED["interpolation"], attribute_value(html, "section", "data-interp"))
  check("#{engine}: section[data-markup]", EXPECTED["markupAttribute"], attribute_value(html, "section", "data-markup"))
  check("#{engine}: turbo-frame[id]", EXPECTED["attribute"], attribute_value(html, "turbo-frame", "id"))
  check("#{engine}: link_to title", EXPECTED["erbClose"], attribute_value(html, "a", "title"))
  link_text = html[%r{<a [^>]*>(.*?)</a>}m, 1]
  check("#{engine}: link_to text", EXPECTED["interpolation"], link_text && CGI.unescapeHTML(link_text))
  %w[LEAKED_IVAR SHELL_RAN].each do |marker|
    $failures << "#{engine}: rendered output contains #{marker}" if html.include?(marker)
  end
  # One opening tag each for section, six p, a and turbo-frame. A literal that
  # broke out of its attribute or text would add or remove an element.
  check("#{engine}: element count", 9, html.scan(/<(?:section|p|a|turbo-frame)[\s>]/).length)
end

# Hand-built `HtmlNode` text is markup source, so the browser decodes it. The
# two adjacent text nodes must not join into a live `<%= ... %>` tag.
def check_hand_built(engine, html)
  raw = element_text(html, "adjacent-text")
  check("#{engine}: #adjacent-text markup", EXPECTED["handBuiltAdjacentText"], raw && CGI.unescapeHTML(raw))
end

erb_source = File.read(File.join(app_dir, "app/views/hostile/_literals.html.erb"))
hand_built_source = File.read(File.join(app_dir, "app/views/hostile/_hand_built.html.erb"))

render_stdlib = lambda do |source|
  ERB.new(source, trim_mode: "-").result(RenderContext.new(false).render_binding(NAME_LOCAL))
end
check_rendered("stdlib ERB", render_stdlib.call(erb_source), false)
check_hand_built("stdlib ERB", render_stdlib.call(hand_built_source))

begin
  require "erubi"
rescue LoadError
  abort "REQUIRE_ERUBI=1 but the erubi gem is not installed" if ENV["REQUIRE_ERUBI"] == "1"
  warn "[rails-literal-escaping] erubi gem not installed; Erubi render check skipped"
else
  # Rails configures Erubi to escape `<%= %>` output unless it is html_safe.
  # `escape: true` with this escape function gives the same behavior here.
  module EscapeUnlessSafe
    def self.h(value)
      value.is_a?(SafeHtml) ? value : CGI.escapeHTML(value.to_s)
    end
  end
  render_erubi = lambda do |source|
    erubi_ruby = Erubi::Engine.new(source, escape: true, escapefunc: "EscapeUnlessSafe.h", trim: true).src
    RenderContext.new(true).render_binding(NAME_LOCAL).eval(erubi_ruby)
  end
  check_rendered("Erubi", render_erubi.call(erb_source), true)
  check_hand_built("Erubi", render_erubi.call(hand_built_source))
  puts "[rails-literal-escaping] Erubi #{Erubi::VERSION} render checked"
end

# --- URL sinks: `SafeUrl.checked` is a runtime scheme allow-list. ---
#
# The compiler rejects a plain String at a URL sink, so user data reaches one
# only through `SafeUrl.checked(...)`. Render the generated template with
# hostile and ordinary values and read back the href that the browser would see.
class SinkContext
  attr_reader :website, :accent, :asset_calls

  def initialize(website, accent = "teal")
    @website = website
    @accent = accent
    @asset_calls = []
  end

  def layer
    3
  end

  # Asset helpers record their source, so the checks below can read the value
  # that Rails would receive.
  %i[javascript_include_tag image_tag audio_tag video_tag].each do |helper|
    define_method(helper) do |source, **_options|
      @asset_calls << [helper, source]
      ""
    end
  end

  def auto_discovery_link_tag(type, url)
    @asset_calls << [:auto_discovery_link_tag, type, url]
    ""
  end

  def note_slug
    "first"
  end

  def reviewed_script
    "window.reviewed = true"
  end

  def hostile_notes_path
    "/hostile_notes"
  end

  def javascript_tag(content)
    "<script>#{content}</script>"
  end

  def highlight(text, _phrase, sanitize:)
    text
  end

  def link_to(text, url, title:)
    "<a id=\"checked-link\" href=\"#{CGI.escapeHTML(url)}\" title=\"#{title}\">#{text}</a>"
  end

  def sink_binding
    binding
  end
end

sink_source = File.read(File.join(app_dir, "app/views/hostile/_allowed_sinks.html.erb"))
sink_href = lambda do |html, id|
  match = html.match(/<a id="#{Regexp.escape(id)}" href="([^"]*)"/)
  match && CGI.unescapeHTML(match[1])
end
{
  "https://example.com/a?b=1" => "https://example.com/a?b=1",
  "HTTP://example.com" => "HTTP://example.com",
  "/hostile/1" => "/hostile/1",
  "#top" => "#top",
  "?page=2" => "?page=2",
  "mailto:ada@example.com" => "mailto:ada@example.com",
  "tel:+15550100" => "tel:+15550100",
  "javascript:alert(1)" => "#",
  "JaVaScRiPt:alert(1)" => "#",
  " javascript:alert(1)" => "#",
  "\njavascript:alert(1)" => "#",
  "java\tscript:alert(1)" => "#",
  "vbscript:msgbox(1)" => "#",
  "data:text/html,alert(1)" => "#",
  "relative/path" => "#",
  "" => "#"
}.each do |website, expected|
  html = ERB.new(sink_source, trim_mode: "-").result(SinkContext.new(website).sink_binding)
  check("SafeUrl.checked href for #{website.inspect}", expected, sink_href.call(html, "checked-href"))
  check("SafeUrl.checked link_to url for #{website.inspect}", expected, sink_href.call(html, "checked-link"))
  check("SafeUrl.unchecked href for #{website.inspect}", website, sink_href.call(html, "unchecked-href"))
  check("route helper href for #{website.inspect}", "/hostile_notes", sink_href.call(html, "route-href"))
  check("literal-prefixed href for #{website.inspect}", "/hostile/first", sink_href.call(html, "prefixed-href"))
  # The accepted prefix forms fix the origin whatever the other locals hold.
  check("number after a lone slash for #{website.inspect}", "/3", sink_href.call(html, "numbered-href"))
  check("literal host prefix for #{website.inspect}", "//cdn.example/first", sink_href.call(html, "host-href"))
  check("route helper with a literal query for #{website.inspect}", "/hostile_notes?slug=first", sink_href.call(html, "route-query-href"))
end

# --- Asset helper sources, `style`, and `srcset`. ---
#
# A script source is a literal or a `TrustedScript`; media and feed sources
# follow the URL rule, so user data arrives through `SafeUrl.checked(...)`.
sink_attr = lambda do |html, id, name|
  match = html.match(/<\w+ id="#{Regexp.escape(id)}"[^>]*? #{name}="([^"]*)"/)
  match && CGI.unescapeHTML(match[1])
end
asset_context = SinkContext.new("javascript:alert(1)")
asset_html = ERB.new(sink_source, trim_mode: "-").result(asset_context.sink_binding)
check("asset helper sources for a hostile website", [
  [:javascript_include_tag, "application"],
  [:javascript_include_tag, "window.reviewed = true"],
  [:image_tag, "badge.png"],
  [:image_tag, "#"],
  [:image_tag, "avatars/first.png"],
  [:audio_tag, "#"],
  [:video_tag, "/hostile_notes"],
  [:auto_discovery_link_tag, :atom, "#"]
], asset_context.asset_calls)
check("literal script src", "/assets/literal.js", sink_attr.call(asset_html, "literal-script-src", "src"))
check("literal srcdoc", "Static document", sink_attr.call(asset_html, "literal-srcdoc", "srcdoc"))
check("literal srcset", "/hostile.png 1x, /hostile-large.png 2x", sink_attr.call(asset_html, "literal-srcset", "srcset"))
check("literal style", "color: teal", sink_attr.call(asset_html, "literal-style", "style"))

# `SafeSrcset.candidates` percent-encodes whitespace and commas in a URL, so
# one URL cannot add a second candidate.
{
  "https://example.com/a.png" => "https://example.com/a.png 1x, /hostile-large.png 2x",
  "/a.png 1x, https://evil.example/b.png 9x" => "/a.png%201x%2C%20https://evil.example/b.png%209x 1x, /hostile-large.png 2x",
  "/a\tb\n.png" => "/a%09b%0A.png 1x, /hostile-large.png 2x",
  "javascript:alert(1)" => "# 1x, /hostile-large.png 2x"
}.each do |website, expected|
  html = ERB.new(sink_source, trim_mode: "-").result(SinkContext.new(website).sink_binding)
  check("SafeSrcset.candidates srcset for #{website.inspect}", expected, sink_attr.call(html, "safe-srcset", "srcset"))
end

# `SafeCss.declarations` keeps a value only when it is plain CSS value text.
# Any other value renders empty, which makes that declaration invalid CSS.
safe_style = ->(value) { "color: #{value}; z-index: 3; --note-accent: #{value};" }
{
  "teal" => "teal",
  "#0af" => "#0af",
  "12.5%" => "12.5%",
  "Helvetica Neue, sans-serif" => "Helvetica Neue, sans-serif",
  "-4px" => "-4px",
  "" => "",
  "red; background: url(//evil.example)" => "",
  "url(//evil.example/leak)" => "",
  "expression(alert(1))" => "",
  "red\n" => "",
  "\\75rl(x)" => "",
  "red\"onmouseover=\"alert(1)" => "",
  "red !important" => "",
  "</style><script>alert(1)</script>" => ""
}.each do |accent, kept|
  html = ERB.new(sink_source, trim_mode: "-").result(SinkContext.new("/", accent).sink_binding)
  check("SafeCss.declarations style for #{accent.inspect}", safe_style.call(kept), sink_attr.call(html, "safe-style", "style"))
end

# --- Value expressions: a Haxe String `+` must render, not raise. ---
#
# Ruby `String#+` raises TypeError for an Integer, `true`, or nil operand. The
# compiler prints a concatenation as one interpolated string, so each value
# below must be the text that Haxe gives. A nil operand prints as empty text
# and a Float prints as Ruby does: a template is Rails output.
class ExpressionContext
  def initialize
    @secret = "LEAKED_IVAR"
  end

  def note_id
    7
  end

  def note_slug
    "first"
  end

  def archived
    true
  end

  def ratio
    1.0
  end

  def missing
    nil
  end

  def javascript_tag(content)
    "<script id=\"helper-script\">#{content}</script>"
  end

  def expression_binding
    binding
  end
end

expression_source = File.read(File.join(app_dir, "app/views/hostile/_expressions.html.erb"))
expression_renders = {
  "stdlib ERB" => -> { ERB.new(expression_source, trim_mode: "-").result(ExpressionContext.new.expression_binding) }
}
if defined?(Erubi)
  # No escape function here: this section compares decoded values, and the
  # helper stand-in returns a plain String that must stay markup.
  expression_renders["Erubi"] = -> { ExpressionContext.new.expression_binding.eval(Erubi::Engine.new(expression_source, trim: true).src) }
end
expression_renders.each do |engine, render|
  begin
    html = render.call
  rescue StandardError, ScriptError => error
    $failures << "#{engine}: expression template raised #{error.class}: #{error.message}"
    next
  end
  check("#{engine}: Int concatenation href", "/hostile/7", sink_href.call(html, "int-href"))
  check("#{engine}: Int, Bool and String concatenation href", "/hostile/7/edit?archived=true&slug=first", sink_href.call(html, "mixed-href"))
  check("#{engine}: Int sum then text", "8 notes", element_text(html, "count"))
  check("#{engine}: String then Int", "first-7", element_text(html, "trailing"))
  check("#{engine}: inert literal text around a value", "\#{`id`} \#@secret %> 7\#{`id`}", attribute_value(html, "p", "title"))
  check("#{engine}: null String operand", "missing:", element_text(html, "missing"))
  check("#{engine}: Float operand keeps Ruby text", "ratio 1.0", element_text(html, "ratio"))
  check("#{engine}: H.javascriptTag child", "window.railshxHelper = 3;", html[%r{<script id="helper-script">(.*?)</script>}m, 1])
  %w[LEAKED_IVAR SHELL_RAN].each do |marker|
    $failures << "#{engine}: expression output contains #{marker}" if html.include?(marker)
  end
end

# --- Migration: record what the migration DSL receives. ---
MIGRATION_LOG = { defaults: [], executes: [] }

module ActiveRecord
  class Migration
    def self.[](_version)
      self
    end

    def create_table(_name)
      yield TableRecorder.new
    end

    def execute(sql)
      MIGRATION_LOG[:executes] << sql
    end

    def reversible
      yield DirectionRecorder.new
    end
  end

  class TableRecorder
    def string(_name, **options)
      MIGRATION_LOG[:defaults] << options[:default]
    end
  end

  class DirectionRecorder
    def up
      yield
    end

    def down
      yield
    end
  end
end

load File.join(app_dir, "db/migrate/20260201000000_create_hostile_notes.rb")
CreateHostileNotes.new.change
check("migration default:", [EXPECTED["migrationDefault"]], MIGRATION_LOG[:defaults])
check("migration execute SQL", EXPECTED["migrationExecutes"], MIGRATION_LOG[:executes])

# --- Routes: record what the route DSL receives at boot. ---
ROUTE_LOG = { defaults: [], constraints: [], gets: [] }

class RouteRecorder
  def draw(&block)
    instance_eval(&block)
  end

  def defaults(**options)
    ROUTE_LOG[:defaults] << options
    yield
  end

  def constraints(**options)
    ROUTE_LOG[:constraints] << options
    yield
  end

  def get(path, **options)
    ROUTE_LOG[:gets] << [path, options]
  end
end

module Rails
  def self.application
    self
  end

  def self.routes
    RouteRecorder.new
  end
end

load File.join(app_dir, "config/routes.rb")
check("routes defaults", [{ note: EXPECTED["routeDefault"] }], ROUTE_LOG[:defaults])
check("routes constraints keys", [[:id]], ROUTE_LOG[:constraints].map(&:keys))
check_regex("routes constraint", EXPECTED["routeConstraintSource"], EXPECTED["routeConstraintMatch"],
            ROUTE_LOG[:constraints].dig(0, :id))
check("routes get", [["notes", { to: "notes#index", as: :notes }], ["notes/:id", { to: "notes#index", as: :note }]],
      ROUTE_LOG[:gets])

# --- Model: record what the validation DSL receives when the class loads. ---
MODEL_LOG = { validates: [] }

class ApplicationRecord
  def self.table_name=(_name); end

  def self.validates(*attributes, **options)
    MODEL_LOG[:validates] << [attributes, options]
  end
end

# The generated model starts with `require "active_record"`.
load_with_stub_requires(File.join(app_dir, "app/models/hostile_account.rb"), "active_record")
check("model validates attributes", [[:handle]], MODEL_LOG[:validates].map(&:first))
check_regex("model format", EXPECTED["modelFormatSource"], EXPECTED["modelFormatMatch"],
            MODEL_LOG[:validates].dig(0, 1, :format, :with))

# --- Generated test: record the description and the assertion arguments. ---
TEST_LOG = { descriptions: [], assert_equal: [] }

module ActiveSupport
  class TestCase
    def self.test(description, &block)
      TEST_LOG[:descriptions] << description
      new.instance_eval(&block)
    end

    def assert_equal(expected, actual)
      TEST_LOG[:assert_equal] << [expected, actual]
    end
  end
end

# The generated test starts with `require "test_helper"`.
load_with_stub_requires(File.join(app_dir, "test/generated/models/hostile_literal_haxe_test.rb"), "test_helper")
check("test description", [EXPECTED["testDescription"]], TEST_LOG[:descriptions])
check("test assert_equal arguments", [EXPECTED["testAssertEqual"]], TEST_LOG[:assert_equal])

check("shell commands started by literals", [], SHELL_CALLS)

unless $failures.empty?
  warn "[rails-literal-escaping] FAILED:"
  $failures.each { |failure| warn "  - #{failure}" }
  exit 1
end
puts "[rails-literal-escaping] Ruby checks passed: ERB render, hand-built markup, URL sink allow-list, asset sources, style and srcset filters, value expressions, migration, routes, model, generated test"
