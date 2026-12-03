# frozen_string_literal: true

# Loads plain (non-Rails) generated output into this process and checks that
# Ruby's core `Math` is still native.
#
#   ruby native_math_check.rb <output-dir>
#
# Why: generated Ruby is meant to be required by ordinary Ruby callers. Haxe
# `Math` returns NaN where Ruby raises `Math::DomainError`, and `Math.log`
# takes one argument in Haxe. If the compiler wrote the Haxe type as
# `module Math`, loading the output would change those methods for every gem
# in the process. The Haxe type is `HxMath` instead.

output = File.expand_path(ARGV.fetch(0))

def check(label, actual, expected)
  return if actual == expected

  abort "[native-math] #{label}: expected #{expected.inspect}, got #{actual.inspect}"
end

native_methods = Math.singleton_methods.sort
native_constants = Math.constants.sort

check("hx_math.rb exists", File.file?(File.join(output, "hx_math.rb")), true)
check("math.rb is not generated", File.exist?(File.join(output, "math.rb")), false)
reopening = Dir.glob("**/*.rb", base: output).select do |file|
  File.read(File.join(output, file)).match?(/^\s*(module|class)\s+(::)?Math\b/)
end
check("files that reopen Math", reopening, [])

# run.rb owns the load order, so load it as a caller would. It also runs the
# program; its output is not part of this check.
require "stringio"
program_output = $stdout
$stdout = StringIO.new
begin
  load File.join(output, "run.rb")
ensure
  $stdout = program_output
end

check("native Math.log arity", Math.log(8, 2), 3.0)
domain_error = begin
  Math.sqrt(-1)
  false
rescue Math::DomainError
  true
end
check("native Math.sqrt domain error", domain_error, true)
check("native Math singleton methods", Math.singleton_methods.sort, native_methods)
check("native Math constants", Math.constants.sort, native_constants)
check("native Math has no Haxe metadata", Math.respond_to?(:__hx_name), false)

check("Haxe Math is a separate module", HxMath.equal?(Math), false)
check("Haxe Math.sqrt", HxMath.sqrt(-1.0).nan?, true)
check("Haxe Math.log", HxMath.log(-1.0).nan?, true)
check("Haxe Math.exp", HxMath.exp(0.0), 1.0)
check("Haxe name", HXRuby.type_class_name(HxMath), "Math")
check("Haxe name as text", HXRuby.stringify(HxMath), "Class<Math>")
check("Type.resolveClass", HXRuby.type_resolve_class("Math").equal?(HxMath), true)

puts "[native-math] OK"
