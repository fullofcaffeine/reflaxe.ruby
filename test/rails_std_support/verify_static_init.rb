# frozen_string_literal: true

# Loads the output of static_init_src the way a Rails application does and runs
# its Main, which prints what the Haxe interpreter prints.
#
#   ruby verify_static_init.rb <output-dir>                   no gems needed
#   ruby verify_static_init.rb <output-dir> --rails eager     boots Rails, eager loading
#   ruby verify_static_init.rb <output-dir> --rails autoload  boots Rails, autoloading
#
# Only the generated initializer may load the std files, so this script requires
# none of them.

require "pathname"

OUTPUT = Pathname.new(File.expand_path(ARGV.fetch(0)))

if ARGV[1] == "--rails"
  require "logger"
  require "rails"

  class StaticInitApp < Rails::Application
    config.root = OUTPUT
    config.eager_load = ARGV.fetch(2) == "eager"
    config.logger = Logger.new(nil)
    config.secret_key_base = "rails-std-support"
    config.autoload_paths << root.join("app/lib/railshx/generated").to_s
    config.eager_load_paths << root.join("app/lib/railshx/generated").to_s
    initializer "railshx.ignore_runtime", before: :set_autoload_paths do
      Rails.autoloaders.main.ignore(Rails.root.join("app/lib/railshx/runtime/hxruby"))
    end
  end

  Rails.application.initialize!
else
  Rails = Module.new
  Rails.define_singleton_method(:root) { OUTPUT }
  load OUTPUT.join("config/initializers/railshx_haxe_std.rb").to_s
  Dir[OUTPUT.join("app/lib/railshx/generated/*.rb").to_s].sort.each { |file| require file }
end

Main.main
