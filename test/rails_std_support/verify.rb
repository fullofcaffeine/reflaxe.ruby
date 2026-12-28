# frozen_string_literal: true

# Loads the rails_std_support output the way a Rails application does and
# checks that every Haxe std reference resolves.
#
#   ruby verify.rb <output-dir>          stub mode: no gems needed
#   ruby verify.rb <output-dir> --rails  boots a real Rails application
#
# Stub mode runs the generated initializer against a minimal `Rails` object.
# It proves that the initializer alone loads the std files and their hxruby
# runtime, and that it asks Zeitwerk to ignore the std directory.
#
# Rails mode boots Rails with `eager_load = true`. Zeitwerk then checks every
# file below each autoload root, so the boot fails if the std directory is not
# ignored or if a generated support class does not autoload.

require "erb"
require "pathname"

output = Pathname.new(File.expand_path(ARGV.fetch(0)))
real_rails = ARGV[1] == "--rails"
std_root = output.join("app/lib/railshx/runtime/haxe_std")
initializer = output.join("config/initializers/railshx_haxe_std.rb")

def check(label, actual, expected)
  return if actual == expected

  abort "[rails-std-support] #{label}: expected #{expected.inspect}, got #{actual.inspect}"
end

if real_rails
  require "logger"
  require "rails"

  class RailsStdSupportApp < Rails::Application
    config.root = Pathname.new(File.expand_path(ARGV.fetch(0)))
    config.eager_load = true
    config.logger = Logger.new(nil)
    config.secret_key_base = "rails-std-support"
    # Generated support classes are top-level constants, so their directory is
    # its own autoload root. The vendored hxruby runtime is not autoloadable.
    # The compiled std directory gets no entry here: the generated initializer
    # must ignore it by itself.
    config.autoload_paths << root.join("app/lib/railshx/generated").to_s
    config.eager_load_paths << root.join("app/lib/railshx/generated").to_s
    initializer "railshx.ignore_runtime", before: :set_autoload_paths do
      Rails.autoloaders.main.ignore(Rails.root.join("app/lib/railshx/runtime/hxruby"))
    end
  end

  Rails.application.initialize!
else
  ignored = []
  autoloader = Object.new
  autoloader.define_singleton_method(:ignore) { |path| ignored << path.to_s }
  autoloaders = Struct.new(:main).new(autoloader)
  rails = Module.new
  rails.define_singleton_method(:root) { output }
  rails.define_singleton_method(:autoloaders) { autoloaders }
  Object.const_set(:Rails, rails)

  load initializer.to_s
  check("ignored directories", ignored, [std_root.to_s])
  require output.join("app/lib/railshx/generated/services/inventory_report").to_s
end

report = Services::InventoryReport
check("read through a sys callback", report.has_content(__FILE__), true)
check("absent path short-circuits", report.has_content(output.join("missing.txt").to_s), false)
# A Ruby caller can supply nil explicitly for Haxe's optional Bool.
{nil => true, false => false, true => true}.each do |binary, expected|
  input = Sys::Io::File_::READ.call(__FILE__, binary)
  begin
    check("binary mode with #{binary.inspect}", input.handle.binmode?, expected)
  ensure
    input.close
  end
end
json = report.summarize([4, 12, 7])
check("summarize", json, '{"count":3,"total":23}')
check("totalFromJson", report.total_from_json(json), 23)
check("stockByName", report.stock_by_name([" bolt", "nut ", "bolt"]), "bolt=2,nut=1")
check("firstLarge hit", report.describe(report.first_large([4, 12, 7], 10)), "large:12")
check("firstLarge miss", report.describe(report.first_large([4, 7], 10)), "none")
check("initialAndLength", report.initial_and_length("a\u{1F680}b"), "a31")
check("average", report.average([4, 12, 7]), 7)
check("rootOfNegative", report.root_of_negative.nan?, true)
check("countedYear", report.counted_year, 2024)

# No-reopen rule: the std files must leave Ruby's own Math and Date untouched.
# A reopened Math would turn domain errors into NaN and break the two-argument
# `Math.log` for every gem; a reopened Date would replace `Date.new`.
require "date"
check("native Math.log arity", Math.log(8, 2), 3.0)
domain_error = begin
  Math.sqrt(-1)
  false
rescue Math::DomainError
  true
end
check("native Math.sqrt domain error", domain_error, true)
check("native Math methods", Math.singleton_methods.map(&:to_s).grep(/__hx|floor|is_nan/), [])
check("native Date.new", Date.new(2024, 1, 1).yday, 1)
check("native Date has no Haxe fields", Date.respond_to?(:__hx_name), false)
check("Haxe Math semantics", HxMath.sqrt(-1.0).nan?, true)
check("Haxe Math.exp", HxMath.exp(0.0), 1.0)
check("Haxe Math keeps its Haxe name", HXRuby.stringify(HxMath), "Class<Math>")
check("Type.resolveClass(\"Math\")", HXRuby.type_resolve_class("Math").equal?(HxMath), true)
check("Type.resolveClass(\"Date\")", HXRuby.type_resolve_class("Date").equal?(HxDate), true)
check("Haxe Date is separate", HxDate.equal?(Date), false)

# The partial's only std reference is in an ERB code tag.
partial = ERB.new(output.join("app/views/inventory/_summary.html.erb").read)
check("bulk partial", partial.result_with_hash(quantities: [4, 12]).include?("Bulk stock"), true)
check("small partial", partial.result_with_hash(quantities: [4]).include?("Bulk stock"), false)

# Closures in ERB code tags share the partial's locals (views.TemplateNamesView).
# Each value is what the Haxe interpreter prints for the same expression; a
# missing paragraph is nil.
names = ERB.new(output.join("app/views/inventory/_names.html.erb").read)
paragraph = ->(html, id) { html[%r{<p id="#{id}">([^<]*)</p>}, 1] }
busy = names.result_with_hash(quantities: [1, 6], codes: ["live", "draft__hx1"], limit: 3, depth: 3)
check("inline temporary keeps its own name", paragraph.(busy, "inline-temp"), "small")
check("closure local named like a partial local", paragraph.(busy, "closure-local"), "large")
check("partial local after the closure", paragraph.(busy, "limit"), "3")
check("string literal keeps __hx1", paragraph.(busy, "literal"), "draft")
check("locals field inside a closure", paragraph.(busy, "over-limit"), "over")
check("recursive local function", paragraph.(busy, "countdown"), "3 2 1 go")
quiet = names.result_with_hash(quantities: [4], codes: ["live"], limit: 9, depth: 1)
check("quiet inline temporary", paragraph.(quiet, "inline-temp"), nil)
check("quiet closure local", paragraph.(quiet, "closure-local"), nil)
check("quiet partial local", paragraph.(quiet, "limit"), "9")
check("quiet string literal", paragraph.(quiet, "literal"), nil)
check("quiet locals field", paragraph.(quiet, "over-limit"), nil)
check("quiet recursive local function", paragraph.(quiet, "countdown"), "1 go")

puts "[rails-std-support] verify OK (#{real_rails ? "Rails #{Rails.version}, eager load" : "initializer stub"})"
