# frozen_string_literal: true

# Compares the generated template expressions with their expected values.
#
#   ruby trees.rb <work-dir> <runtime-dir>
#
# <work-dir> holds the ERB files and the same expressions as ordinary generated
# Ruby (out/), cases.json, and the values of the Haxe interpreter (oracle.json).
# This file needs no gem: it reads each `<%= ... %>` and evaluates its Ruby with
# the locals.

require "json"

work, runtime = ARGV
$LOAD_PATH.unshift(runtime)
require "hxruby/core"
Dir[File.join(work, "out/app/lib/railshx/{runtime/{hxruby,haxe_std},generated/oracle}/**/*.rb")].sort.reverse_each do |path|
  require File.expand_path(path) unless path.end_with?("hxruby/core.rb")
end

cases = JSON.parse(File.read(File.join(work, "cases.json")))
oracle = JSON.parse(File.read(File.join(work, "oracle.json")))
environments = cases.fetch("environments")
trees = cases.fetch("trees")
names = environments.first.keys

files = Dir[File.join(work, "out/app/views/grouping/_trees*.html.erb")].sort_by { |path| path[/_trees(\d+)/, 1].to_i }
printed = files.flat_map { |path| File.read(path).scan(%r{^<p><%= (.*?) %></p>$}m).flatten }
abort "[view grouping] expected #{trees.length} expressions, found #{printed.length}" unless printed.length == trees.length

# A nested shift can ask for terabytes. Both texts then fail in the same way.
Integer.prepend(Module.new do
  def <<(count)
    count > 4096 ? raise(RangeError, "shift width too big") : super
  end
end)

# JSON has no 4.0, so the Float local comes back as an Integer.
environments.each { |environment| environment["f"] = environment.fetch("f").to_f }
oracles = Oracle.constants.sort_by { |name| name[/\d+/].to_i }.map { |name| Oracle.const_get(name) }

# A `%` by zero, for example, must fail in both texts.
def value(callable, arguments)
  callable.call(*arguments)
rescue ZeroDivisionError, RangeError, FloatDomainError, NameError, TypeError, ArgumentError
  "error"
end

# Ruby does not wrap an Int result at 32 bits, and the interpreter does.
def same_int?(left, right)
  [left, right].all? { |text| text.match?(/\A-?\d+\z/) } && (left.to_i - right.to_i) % (1 << 32) == 0
end

# `text` holds a Float in its Ruby text, or is the length of such a text.
def float_text?(text, expected)
  text.is_a?(Integer) ? text > expected.to_i : text.to_s.match?(/\d\.\d/)
end

ordinary = environments.map { |environment| oracles.flat_map { |oracle_class| oracle_class.values(environment) } }

def compile(names, code)
  # The parameters shadow nothing: this method has no locals of these names.
  Object.new.instance_eval("->(#{names.join(', ')}) { #{code} }")
rescue SyntaxError
  nil
end

verbose = $VERBOSE
$VERBOSE = nil
failures = trees.each_with_index.filter_map do |tree, index|
  view = compile(names, printed[index])
  before = compile(names, tree["ruby"])
  environments.each_with_index do |environment, row|
    expected = ordinary[row][index]
    interpreted = oracle[row][index]
    if tree["plain"] && expected != interpreted && !same_int?(expected, interpreted)
      break "#{tree['haxe']}\n    ordinary Ruby gives #{expected}, and the interpreter #{interpreted} with #{environment}"
    end

    # A view prints a Float as Ruby does, so its exact text is only compared
    # where the text of 1.x was right: it must not change.
    actual = view ? value(view, environment.values) : "a SyntaxError"
    text = value(before, environment.values)
    # The text of a Float that was a Ruby Float in 1.x is the Ruby text in a view
    # (docs/profiles.md, "Text Of Values"), also inside a String.
    next if tree["float_text"] && actual.to_s == text.to_s && float_text?(text, expected)

    kept = HXRuby.stringify(text) == expected
    next if HXRuby.stringify(actual) == expected && (!kept || actual.to_s == text.to_s)

    break "#{tree['haxe']}\n    ERB: #{printed[index]}\n    expected #{kept ? text : expected}, got #{actual} with #{environment}"
  end.then { |result| result.is_a?(String) ? result : nil }
end
$VERBOSE = verbose

if failures.any?
  abort "[view grouping] #{failures.length} of #{trees.length} expressions have a wrong value:\n  #{failures.first(12).join("\n  ")}"
end
plain = trees.count { |tree| tree["plain"] }
puts "[components] view operators OK (#{trees.length} trees against ordinary Ruby, #{plain} of them also against the Haxe interpreter)"
