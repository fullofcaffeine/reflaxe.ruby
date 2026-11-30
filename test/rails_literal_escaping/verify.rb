# frozen_string_literal: true

# Ruby-level proof for the RailsHx literal-escaping contract.
#
# Usage: ruby verify.rb GENERATED_APP_DIR EXPECTED_JSON
#
# The snapshots show what the compiler prints. This script proves what Ruby does
# with it: it renders the generated ERB and evaluates the generated migration,
# routes and test files against small recording stubs, then compares every
# string that Ruby produced with the Haxe source text in expected.json.
# A value that differs means Ruby interpreted part of a Haxe literal.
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

# Any shell command that a literal starts is recorded here. The list must stay empty.
SHELL_CALLS = []

# The object whose binding renders the template. `@secret` and the backtick
# override make an interpolated literal visible instead of silent.
class RenderContext
  def initialize(escape_output)
    @secret = "LEAKED_IVAR"
    @escape_output = escape_output
  end

  def `(command)
    SHELL_CALLS << command
    "SHELL_RAN"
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

erb_source = File.read(File.join(app_dir, "app/views/hostile/_literals.html.erb"))

stdlib_context = RenderContext.new(false)
stdlib_html = ERB.new(erb_source, trim_mode: "-").result(stdlib_context.render_binding(NAME_LOCAL))
check_rendered("stdlib ERB", stdlib_html, false)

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
  erubi_ruby = Erubi::Engine.new(erb_source, escape: true, escapefunc: "EscapeUnlessSafe.h", trim: true).src
  erubi_html = RenderContext.new(true).render_binding(NAME_LOCAL).eval(erubi_ruby)
  check_rendered("Erubi", erubi_html, true)
  puts "[rails-literal-escaping] Erubi #{Erubi::VERSION} render checked"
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
ROUTE_LOG = { defaults: [], gets: [] }

class RouteRecorder
  def draw(&block)
    instance_eval(&block)
  end

  def defaults(**options)
    ROUTE_LOG[:defaults] << options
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
check("routes get", [["notes", { to: "notes#index", as: :notes }]], ROUTE_LOG[:gets])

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

Dir.mktmpdir("railshx-literal-escaping") do |stub_dir|
  # The generated test starts with `require "test_helper"`.
  File.write(File.join(stub_dir, "test_helper.rb"), "")
  $LOAD_PATH.unshift(stub_dir)
  load File.join(app_dir, "test/generated/models/hostile_literal_haxe_test.rb")
  $LOAD_PATH.delete(stub_dir)
end
check("test description", [EXPECTED["testDescription"]], TEST_LOG[:descriptions])
check("test assert_equal arguments", [EXPECTED["testAssertEqual"]], TEST_LOG[:assert_equal])

check("shell commands started by literals", [], SHELL_CALLS)

unless $failures.empty?
  warn "[rails-literal-escaping] FAILED:"
  $failures.each { |failure| warn "  - #{failure}" }
  exit 1
end
puts "[rails-literal-escaping] Ruby checks passed: ERB render, migration, routes, generated test"
