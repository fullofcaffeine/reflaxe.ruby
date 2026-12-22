# frozen_string_literal: true

# Compares the generated template expressions with their expected values.
#
#   ruby trees.rb <work-dir> <runtime-dir>
#
# <work-dir> holds the ERB files (out/), cases.json, and oracle.json. This file
# needs no gem: it reads each `<%= ... %>` and evaluates its Ruby with the locals.

require "json"

work, runtime = ARGV
$LOAD_PATH.unshift(runtime)
require "hxruby/core"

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

# A division by zero, for example, must fail in both texts.
def value(callable, arguments)
  callable.call(*arguments).to_s
rescue ZeroDivisionError, RangeError, FloatDomainError, NameError, TypeError, ArgumentError => error
  error.class.name
end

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
  reference = tree["plain"] ? nil : compile(names, tree["ruby"])
  environments.each_with_index do |environment, row|
    expected = tree["plain"] ? oracle[row][index] : value(reference, environment.values)
    actual = view ? value(view, environment.values) : "a SyntaxError"
    next if actual == expected

    break "#{tree['haxe']}\n    ERB: #{printed[index]}\n    expected #{expected}, got #{actual} with #{environment}"
  end.then { |result| result.is_a?(String) ? result : nil }
end
$VERBOSE = verbose

if failures.any?
  abort "[view grouping] #{failures.length} of #{trees.length} expressions have a wrong value:\n  #{failures.first(12).join("\n  ")}"
end
plain = trees.count { |tree| tree["plain"] }
puts "[components] view operator grouping OK (#{trees.length} trees, #{plain} against the Haxe interpreter)"
