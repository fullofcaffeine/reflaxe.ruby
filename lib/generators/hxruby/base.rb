# frozen_string_literal: true

begin
  require "rails/generators"
rescue LoadError
  # Test environments can provide a small Rails::Generators stub.
end

module Hxruby
  module GeneratorSupport
    # Rails generators exit with status 0 after a Thor::Error. A refused
    # generator must fail the command, so scripts and CI can see it.
    module FailureStatus
      def exit_on_failure?
        true
      end
    end

    def self.included(generator)
      generator.extend(FailureStatus)
    end

    # Runs a generator. Thor prints a Thor::Error as a message with no backtrace
    # and exits with a failure status.
    #
    # Rails gives each generator the option `--pretend` and the command
    # `bin/rails destroy`. The generators write their files without the actions
    # of Thor, so both have their rule here.
    def hxruby_generate(&block)
      hxruby_refuse_destroy!
      report = ->(status, path) { say_status(status, path, HXRUBY_STATUS_COLORS.fetch(status)) } if respond_to?(:say_status, true)
      HXRuby::Generators::Common.with_report(report, pretend: hxruby_flag?(:pretend), skip: hxruby_flag?(:skip), &block)
      say "No file changed, because of --pretend." if hxruby_flag?(:pretend) && respond_to?(:say, true)
    rescue HXRuby::Generators::Error => error
      raise error unless defined?(Thor::Error)

      raise Thor::Error, error.message
    end

    HXRUBY_STATUS_COLORS = { create: :green, identical: :blue, force: :yellow, skip: :yellow }.freeze

    # `bin/rails destroy` runs the same method as `generate`. Without this check
    # it would write the files again.
    def hxruby_refuse_destroy!
      return unless respond_to?(:behavior) && behavior == :revoke

      raise HXRuby::Generators::Error, "`bin/rails destroy` cannot remove the files of a RailsHx generator. No file changed. " \
        "Delete the Haxe sources and the route yourself. The next compile removes the Ruby files that it wrote from them."
    end

    # Rails parses each `name:type` argument itself before a generator runs, and
    # stops on every type that it does not know: `title:String` always, and
    # `count:bigint` on SQLite. `HXRuby::Generators::Field` reads the arguments,
    # so they stay as the user wrote them. The name check of Rails stays.
    def parse_attributes!
      attribute = Rails::Generators::GeneratedAttribute if defined?(Rails::Generators::GeneratedAttribute)
      return unless attribute.respond_to?(:dangerous_name?)

      Array(attributes).each do |entry|
        name = entry.to_s[/\A[^:]*/]
        next unless attribute.dangerous_name?(name)

        raise Thor::Error, "Could not generate field '#{name}', as it is already defined by Active Record."
      end
    end

    # The model name of the command line. Rails writes the singular of a plural
    # name and says so. A model source that exists keeps its name.
    def hxruby_model_name(models_dir = "src_haxe/models")
      return class_name if hxruby_flag?(:force_plural)

      output = File.expand_path(hxruby_option(:output, "."), hxruby_destination_root)
      singular = HXRuby::Generators::ModelNames.singular_of_plural(class_name, root: output, models_dir: models_dir)
      return class_name unless singular

      puts "[hxruby] The model name #{class_name} is a plural, so the singular #{singular} is used, as in Rails. Use --force-plural to keep #{class_name}."
      singular
    end

    def hxruby_destination_root
      if respond_to?(:destination_root) && destination_root
        destination_root
      else
        Dir.pwd
      end
    end

    def hxruby_option(name, default = nil)
      if options.respond_to?(:[])
        options[name.to_s] || options[name.to_sym] || default
      else
        default
      end
    end

    def hxruby_flag?(name)
      value = hxruby_option(name, false)
      value == true || value.to_s == "true" || value.to_s == "1"
    end

    def hxruby_app_name(default = "RailsHxApp")
      explicit = respond_to?(:app_name) ? app_name : nil
      return explicit unless explicit.to_s.empty?

      if defined?(Rails) && Rails.respond_to?(:application) && Rails.application
        app_class = Rails.application.class
        return app_class.module_parent_name if app_class.respond_to?(:module_parent_name)
      end

      default
    end

    def hxruby_rails_command
      bin_rails = File.join(hxruby_destination_root, "bin", "rails")
      File.exist?(bin_rails) ? bin_rails : "rails"
    end
  end
end
