# frozen_string_literal: true

# Loads one generated file the way Rails loads its kind, in a booted
# application, and runs code in it that needs the hxruby runtime. Each kind
# runs in its own process: another generated file must not be the reason that
# the runtime is present.
#
#   ruby verify_runtime_reach.rb <output-dir> --rails <eager|autoload> <preview|test|exception|enum>

require "logger"
require "pathname"
require "rails"
require "action_mailer/railtie"

output = Pathname.new(File.expand_path(ARGV.fetch(0)))
kind = ARGV.fetch(3)

class RuntimeReachApp < Rails::Application
  config.root = Pathname.new(File.expand_path(ARGV.fetch(0)))
  config.eager_load = ARGV.fetch(2) == "eager"
  config.logger = Logger.new(nil)
  config.secret_key_base = "runtime-reach"
  config.action_mailer.delivery_method = :test
  config.action_mailer.show_previews = true
  config.action_mailer.preview_paths = [root.join("test/mailers/previews").to_s]
  config.autoload_paths << root.join("app/lib/railshx/generated").to_s
  config.eager_load_paths << root.join("app/lib/railshx/generated").to_s
  initializer "railshx.ignore_runtime", before: :set_autoload_paths do
    Rails.autoloaders.main.ignore(Rails.root.join("app/lib/railshx/runtime"))
  end
end

Rails.application.initialize!

case kind
when "preview"
  puts ActionMailer::Preview.find("note_mailer").call(:note).subject
when "test"
  require "minitest"
  require "active_support/test_case"
  Minitest.seed = 1
  # The generated file requires `test_helper`, which loads the application.
  helper = output.join("test/test_helper.rb")
  helper.write("# Written by verify_runtime_reach.rb: the application is loaded.\n")
  $LOAD_PATH.unshift(helper.dirname.to_s)
  load output.join("test/generated/note_text_haxe_test.rb").to_s
  result = NoteTextHaxeTest.new(NoteTextHaxeTest.runnable_methods.first).run
  puts result.passed? ? "passed" : result.failures.map { |failure| failure.message.lines.first }.join
when "exception"
  puts Services::KindText.refused("no")
  puts Services::KindText.checked_label("no")
when "enum"
  puts Services::KindText.of(Models::NoteKind.named("n"))
else
  abort "unknown kind #{kind}"
end
