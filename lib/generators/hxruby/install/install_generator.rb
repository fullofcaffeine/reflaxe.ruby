# frozen_string_literal: true

require_relative "../base"
require "hxruby/generators/app"

if defined?(Rails::Generators::Base)
  module Hxruby
    class InstallGenerator < Rails::Generators::Base
      include GeneratorSupport

      desc "Install RailsHx compile/watch files into a Rails app. " \
        "Existing Rails-owned files are kept: the install adds two pins to config/importmap.rb, " \
        "prints the lines to add to other files, and checks every target before it writes."
      argument :app_name, type: :string, required: false
      class_option :source, type: :string, default: "src_haxe", desc: "Haxe source directory"
      class_option :main, type: :string, default: "Main", desc: "Haxe server main class"
      class_option :rails_output_root, type: :string, default: "app/haxe_gen", desc: "Generated Rails Ruby output root, relative to the Rails app or engine"
      class_option :routes, type: :string, default: "auto", desc: "Route mode: auto, haxe, snippet, rails, or none. auto keeps a Rails-owned config/routes.rb (rails) and uses haxe when the app has none"
      class_option :force, type: :boolean, default: false, desc: HXRuby::Generators::App::FORCE_HELP

      # Rails generators exit with status 0 after a Thor::Error. A refused
      # install must fail the command, so scripts and CI can see it.
      def self.exit_on_failure?
        true
      end

      def install_railshx
        args = [
          "--output", hxruby_destination_root,
          "--name", hxruby_app_name,
          "--source", hxruby_option(:source, "src_haxe"),
          "--main", hxruby_option(:main, "Main"),
          "--rails-output-root", hxruby_option(:rails_output_root, "app/haxe_gen"),
          "--routes", hxruby_option(:routes, "auto"),
        ]
        args << "--force" if hxruby_flag?(:force)
        HXRuby::Generators::App.run(args)
      rescue HXRuby::Generators::Error => error
        # The install checks every target before it writes, so this is a clean
        # refusal. Thor prints a Thor::Error as a message with no backtrace
        # and exits with a failure status.
        raise error unless defined?(Thor::Error)

        raise Thor::Error, error.message
      end
    end
  end
end
