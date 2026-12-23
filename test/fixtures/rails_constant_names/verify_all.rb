# frozen_string_literal: true

# Loads a generated tree through Zeitwerk with the generated initializer, and
# without Rails: a stub gives the initializer the two things that it uses.
# Exit status 3: the zeitwerk gem is not installed.
begin
  require "zeitwerk"
rescue LoadError
  exit 3
end
require "pathname"

output = Pathname.new(File.expand_path(ARGV.fetch(0)))
loader = Zeitwerk::Loader.new
loader.push_dir(output.join("app/lib/railshx/generated").to_s)
Rails = Module.new
Rails.define_singleton_method(:root) { output }
Rails.define_singleton_method(:autoloaders) { Struct.new(:main).new(loader) }
Dir[output.join("config/initializers/*.rb").to_s].sort.each { |file| require file }
require output.join("app/lib/railshx/runtime/hxruby/core").to_s
loader.setup
loader.eager_load
Main.main
