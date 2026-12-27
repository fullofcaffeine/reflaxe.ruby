# frozen_string_literal: true

require "optparse"
require_relative "common"
require_relative "field"
require_relative "migration"
require_relative "model_names"

module HXRuby
  module Generators
    class Model
      PACKAGE_PATTERN = /\A[A-Za-z_][A-Za-z0-9_]*(?:[.][A-Za-z_][A-Za-z0-9_]*)*\z/

      def self.run(argv)
        new(parse(argv)).run
      end

      def self.parse(argv)
        options = {
          name: nil,
          attributes: [],
          output: ".",
          haxe_dir: "src_haxe/models",
          migration_dir: "src_haxe/migrations",
          package: "models",
          migration_package: "migrations",
          timestamp: nil,
          migration_version: nil,
          known_models: "",
          validate: [],
          skip_migration: false,
          pretend: false,
          force: false,
        }
        parser = OptionParser.new do |opts|
          opts.banner = "Usage: hxruby:model NAME [field:type[!][:index|:uniq] ...] [options]"
          opts.on("--output PATH") { |value| options[:output] = value }
          opts.on("--haxe-dir PATH") { |value| options[:haxe_dir] = value }
          opts.on("--migration-dir PATH") { |value| options[:migration_dir] = value }
          opts.on("--package NAME") { |value| options[:package] = value }
          opts.on("--migration-package NAME") { |value| options[:migration_package] = value }
          opts.on("--timestamp VALUE") { |value| options[:timestamp] = value }
          opts.on("--migration-version VALUE") { |value| options[:migration_version] = value }
          opts.on("--known-models LIST") { |value| options[:known_models] = value }
          opts.on("--validate RULE") { |value| options[:validate] << value }
          opts.on("--skip-migration") { options[:skip_migration] = true }
          opts.on("--pretend") { options[:pretend] = true }
          opts.on("--force") { options[:force] = true }
        end
        remaining = parser.parse!(argv)
        options[:name] = remaining.shift
        options[:attributes] = remaining
        raise Error, "Missing required model NAME" if options[:name].to_s.empty?

        options
      end

      def initialize(options)
        @entries = options.fetch(:attributes)
        @fields = Field.parse_all(@entries)
        @output_dir = File.expand_path(options.fetch(:output))
        @haxe_dir = Common.safe_relative_path(options.fetch(:haxe_dir), label: "--haxe-dir")
        @migration_dir = Common.safe_relative_path(options.fetch(:migration_dir), label: "--migration-dir")
        @package_name = options.fetch(:package)
        @migration_package = options.fetch(:migration_package)
        @names = ModelNames.new(options.fetch(:name), root: @output_dir, models_dir: @haxe_dir, migrations_dir: @migration_dir)
        @model_name = @names.model
        @model_dir = @names.directory(@haxe_dir)
        @model_package = @names.package(@package_name)
        @timestamp = options.fetch(:timestamp)
        @migration_version = options.fetch(:migration_version)
        @known_models = Common.split_csv(options.fetch(:known_models))
        @validations = options.fetch(:validate).map { |entry| parse_validation(entry) }
        @skip_migration = options.fetch(:skip_migration)
        @pretend = options.fetch(:pretend)
        @force = options.fetch(:force)
        validate_static_options!
      end

      def run
        model_source = render_model
        model_relative_path = File.join(@model_dir, "#{@model_name}.hx")
        # A migration that cannot be written stops the generator before the model is.
        migration = Migration.new(Migration.parse(migration_args).merge(table: @names.table, target_dirs: [@model_dir, @haxe_dir])).prepare unless @skip_migration

        if @pretend
          puts "# #{model_relative_path}"
          puts model_source
          target_interfaces.each { |path, source| puts "", "# #{path}", source }
          if migration
            puts
            migration.run
          end
          return
        end

        Common.write_file(
          File.join(@output_dir, model_relative_path),
          model_source,
          force: @force,
          root: @output_dir,
          kind: "haxe_model_source",
          source: "hxruby:model"
        )
        target_interfaces.each do |path, source|
          Common.write_file(File.join(@output_dir, path), source, force: false, root: @output_dir, kind: "haxe_model_source", source: "hxruby:model")
        end
        migration&.run
        missing_target_notices.each { |notice| puts "[hxruby:model] #{notice}" }
      end

      private

      def validate_static_options!
        raise Error, "--package must be a safe Haxe package" unless @package_name.match?(PACKAGE_PATTERN)
        raise Error, "--migration-package must be a safe Haxe package" unless @migration_package.match?(PACKAGE_PATTERN)
        raise Error, "--migration-version must look like 7.1 or 8.1" unless @migration_version.nil? || @migration_version.match?(/\A[0-9]+[.][0-9]+\z/)
        if @timestamp && !@timestamp.match?(/\A[0-9]{14}\z/)
          raise Error, "--timestamp must be a 14-digit Rails migration timestamp"
        end
        @known_models.each do |model|
          raise Error, "--known-models entries must be Haxe type paths" unless model.match?(PACKAGE_PATTERN)
        end
        Field.reject_model_names!(@fields, timestamps: true)
        @validations.each do |validation|
          field = field_named(validation.fetch(:field))
          raise Error, "--validate target #{validation.fetch(:field)} must match a generated attribute" unless field
          next unless field.reference?

          raise Error, "--validate cannot check the reference #{field.name}. Write #{field.name}:references! to require it, or #{field.name}:references:uniq for a unique index."
        end
      end

      def render_model
        lines = [
          "package #{@model_package};",
          "",
          "// Generated by HXRuby::Generators::Model.",
          "// Type safety: Rails fields, references, associations, and validations",
          "// are represented as typed Haxe metadata before Ruby/Rails runs.",
          "@:railsModel(#{Common.haxe_string(@names.table)})",
          "@:railsTimestamps",
          "class #{@model_name} extends rails.active_record.Base<#{@model_name}> {",
          Field::ID_LINE,
        ]
        @fields.each do |field|
          lines << ""
          lines.concat(field.model_lines(@model_name).map { |line| line.empty? ? line : "\t#{line}" })
        end
        @validations.each do |validation|
          lines << ""
          lines << "\t@:validates({#{validation.fetch(:kind)}: true})"
          lines << "\tpublic var #{validation.fetch(:field)}Validation:rails.ActiveRecord.Validation<#{field_named(validation.fetch(:field)).haxe_type(@model_name)}>;"
        end
        lines << ""
        lines.concat(Field.timestamp_lines)
        lines << "}"
        lines.concat(@fields.flat_map { |field| field.declared_types(@model_name) })
        lines << ""
        lines.join("\n")
      end

      # The interface of each polymorphic reference that the app does not have yet.
      def target_interfaces
        @target_interfaces ||= @fields.select(&:polymorphic?).filter_map do |field|
          path = File.join(@model_dir, "#{field.target}.hx")
          [path, field.target_interface_source(@model_package)] unless File.exist?(File.join(@output_dir, path))
        end.to_h
      end

      def missing_target_notices
        Field.missing_target_notices(@fields, @output_dir, [@model_dir, @haxe_dir], @model_package, own_model: @model_name)
      end

      def migration_args
        args = [
          @names.migration,
          *@entries,
          "--output", @output_dir,
          "--haxe-dir", @migration_dir,
          "--package", @migration_package,
        ]
        args += ["--migration-version", @migration_version] if @migration_version
        args += ["--timestamp", @timestamp] if @timestamp
        args += ["--known-models", @known_models.join(",")] unless @known_models.empty?
        args << "--force" if @force
        args << "--pretend" if @pretend
        args
      end

      def parse_validation(entry)
        field, kind = entry.to_s.split(",", 2).map(&:strip)
        raise Error, "Invalid validation #{entry.inspect}. Expected field,presence or field,uniqueness." if field.to_s.empty? || kind.to_s.empty?
        unless %w[presence uniqueness].include?(kind)
          raise Error, "Unsupported validation #{kind.inspect}. Supported validations: presence, uniqueness."
        end

        { field: field, kind: kind }
      end

      def field_named(name)
        @fields.find { |field| field.name == name }
      end
    end
  end
end
