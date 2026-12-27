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
      class_option :main, type: :string, desc: "Also write this Haxe main class. The build does not need one"
      class_option :rails_output_root, type: :string, default: "app/haxe_gen", desc: "Generated Rails Ruby output root, relative to the Rails app or engine"
      class_option :routes, type: :string, default: "auto", desc: "Route mode: auto, haxe, snippet, rails, or none. auto keeps a Rails-owned config/routes.rb (rails) and uses haxe when the app has none"
      class_option :force, type: :boolean, default: false, desc: HXRuby::Generators::App::FORCE_HELP

      def install_railshx
        args = [
          "--output", hxruby_destination_root,
          "--name", hxruby_app_name,
          "--source", hxruby_option(:source, "src_haxe"),
          "--rails-output-root", hxruby_option(:rails_output_root, "app/haxe_gen"),
          "--routes", hxruby_option(:routes, "auto"),
        ]
        args.push("--main", hxruby_option(:main)) if hxruby_option(:main)
        args << "--force" if hxruby_flag?(:force)
        # The install checks every target before it writes, so an error is a clean refusal.
        hxruby_generate { HXRuby::Generators::App.run(args) }
      end
    end
  end
end
