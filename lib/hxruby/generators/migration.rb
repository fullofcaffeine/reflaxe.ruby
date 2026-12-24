# frozen_string_literal: true

require "optparse"
require_relative "common"
require_relative "adopt"
require_relative "field"
require_relative "model_names"
require_relative "rails_app"

module HXRuby
  module Generators
    class Migration
      PACKAGE_PATTERN = /\A[A-Za-z_][A-Za-z0-9_]*(?:[.][A-Za-z_][A-Za-z0-9_]*)*\z/

      def self.run(argv)
        new(parse(argv)).run
      end

      def self.parse(argv)
        options = {
          name: nil,
          attributes: [],
          output: ".",
          haxe_dir: "src_haxe/migrations",
          package: "migrations",
          timestamp: nil,
          migration_version: nil,
          known_models: "",
          external_tables: [],
          from_schema: nil,
          pretend: false,
          force: false,
          timestamps: true,
          owner: "hxruby:migration",
          table: nil,
          target_dirs: ["src_haxe/models"],
        }
        parser = OptionParser.new do |opts|
          opts.banner = "Usage: hxruby:migration NAME [field:type[!][:index|:uniq] ...] [options]"
          opts.on("--output PATH") { |value| options[:output] = value }
          opts.on("--haxe-dir PATH") { |value| options[:haxe_dir] = value }
          opts.on("--package NAME") { |value| options[:package] = value }
          opts.on("--timestamp VALUE") { |value| options[:timestamp] = value }
          opts.on("--migration-version VALUE") { |value| options[:migration_version] = value }
          opts.on("--known-models LIST") { |value| options[:known_models] = value }
          opts.on("--external-table TABLE") { |value| options[:external_tables] += Common.split_csv(value) }
          opts.on("--from-schema [PATH]") { |value| options[:from_schema] = value || "db/schema.rb" }
          opts.on("--pretend") { options[:pretend] = true }
          opts.on("--force") { options[:force] = true }
        end
        remaining = parser.parse!(argv)
        options[:name] = remaining.shift
        options[:attributes] = remaining
        raise Error, "Missing required migration NAME" if options[:name].to_s.empty?

        options
      end

      def initialize(options)
        @name = class_name(options.fetch(:name))
        @entries = options.fetch(:attributes)
        @attributes = Field.parse_all(@entries)
        @output_dir = File.expand_path(options.fetch(:output))
        @haxe_dir = Common.safe_relative_path(options.fetch(:haxe_dir), label: "--haxe-dir")
        @package_name = options.fetch(:package)
        # A second run keeps both values, because a database can have run the migration.
        earlier = File.join(@output_dir, relative_path)
        @earlier = File.file?(earlier) ? File.read(earlier) : ""
        @timestamp = options.fetch(:timestamp) || @earlier[/\btimestamp:\s*"([0-9]{14})"/, 1] || Common.next_migration_timestamp(@output_dir, [@haxe_dir])
        @migration_version = options.fetch(:migration_version) || @earlier[/\bversion:\s*"([0-9.]+)"/, 1] || RailsApp.migration_version(@output_dir)
        @known_models = Common.split_csv(options.fetch(:known_models))
        @external_tables = options.fetch(:external_tables).map { |table| safe_table_name(table, "--external-table") }
        @from_schema = options.fetch(:from_schema)
        @schema_path = nil
        @pretend = options.fetch(:pretend)
        @force = options.fetch(:force)
        # `hxruby:model` and `hxruby:scaffold` compose this generator. These
        # options are not command-line flags.
        @timestamps = options.fetch(:timestamps)
        @owner = options.fetch(:owner)
        @table = options.fetch(:table)
        @target_dirs = options.fetch(:target_dirs)
        validate_static_options!
      end

      # Checks the migration and its place in the app, and writes nothing. A
      # generator that writes other files first calls it before the first one.
      def prepare
        @source ||= begin
          plan = migration_plan
          reject_other_columns!(plan) unless @force
          render_migration(plan).tap { validate_existing_migrations!(relative_path) }
        end
        self
      end

      def run
        source = prepare.source

        if @pretend
          puts "# #{relative_path}"
          puts source
          return
        end

        Common.write_file(
          File.join(@output_dir, relative_path),
          source,
          force: @force,
          root: @output_dir,
          kind: "haxe_migration_source",
          source: @owner
        )
      end

      protected

      attr_reader :source

      private

      def relative_path
        File.join(@haxe_dir, "#{@name}.hx")
      end

      TABLE_ITEM = /\b(?:Column|Reference|Index)\(\[?"(\w+)"[^\n]*/

      # A migration that ran does not run again. So a second run with other fields
      # would change the source and the model, but not the table.
      def reject_other_columns!(plan)
        return unless plan.fetch(:mode) == "create" && @earlier.include?("CreateTable(")

        old, new = [@earlier, plan.fetch(:operations).join("\n")].map { |text| text.to_enum(:scan, TABLE_ITEM).map { $&.delete_suffix(",") } }
        return if old == new

        names = old.map { |item| item[TABLE_ITEM, 1] }
        added = @attributes.each_index.reject { |index| names.include?(@attributes[index].column) }
        camel = ->(name) { Common.camelize(name) }
        message = "#{relative_path} already makes the table #{plan.fetch(:table)} with other columns, and Rails does not run a migration twice."
        if added.any?
          name = "Add#{added.map { |index| camel.call(@attributes[index].column) }.join("And")}To#{camel.call(plan.fetch(:table))}"
          message += " Add the new columns with their own migration: bin/rails generate hxruby:migration #{name} #{added.map { |index| shell_word(@entries[index]) }.join(" ")}. Then add the fields to the model."
        end
        raise Error, "#{message} If no database has run it, use --force to write it again."
      end

      def shell_word(text)
        text.match?(/[{}!<>]/) ? "'#{text}'" : text
      end

      def validate_static_options!
        raise Error, "Migration name must be a safe Ruby/Haxe class name" unless @name.match?(/\A[A-Z][A-Za-z0-9_]*\z/)
        raise Error, "--timestamp must be a 14-digit Rails migration timestamp" unless @timestamp.match?(Common::MIGRATION_TIMESTAMP_PATTERN)
        raise Error, "--migration-version must look like 7.1 or 8.1" unless @migration_version.match?(/\A[0-9]+[.][0-9]+\z/)
        raise Error, "--package must be a safe Haxe package" unless @package_name.match?(PACKAGE_PATTERN)

        if @from_schema
          @schema_path = File.expand_path(@from_schema, @output_dir)
          Common.assert_inside_root!(@schema_path, @output_dir)
          raise Error, "--from-schema must point to an existing schema file" unless File.file?(@schema_path)
        end

        @known_models.each do |model|
          raise Error, "--known-models entries must be Haxe type paths" unless model.match?(PACKAGE_PATTERN)
        end
      end

      def migration_plan
        case @name
        when /\ACreate(.+)\z/
          create_table_plan(Regexp.last_match(1))
        when /\AAdd(.+?)RefTo(.+)\z/
          reference_name = Common.file_name(Regexp.last_match(1))
          alter_table_plan("add", Regexp.last_match(2), default_attributes: (["#{reference_name}:references"] if @attributes.empty?))
        when /\AAdd(.+?)To(.+)\z/
          alter_table_plan("add", Regexp.last_match(2))
        when /\ARemove(.+?)From(.+)\z/
          alter_table_plan("remove", Regexp.last_match(2))
        else
          raise Error, "Unsupported migration name #{@name}. Use CreateTableName, AddFieldToTable, RemoveFieldFromTable, or AddUserRefToTodos style names."
        end
      end

      def create_table_plan(raw_table)
        table = table_name(raw_table)
        raise Error, "Create migrations require at least one attribute" if @attributes.empty? && @owner == "hxruby:migration"
        Field.reject_generated_columns!(@attributes, timestamps: @timestamps)
        validate_schema_create!(table) if @from_schema

        {
          table: table,
          mode: "create",
          operations: [[
            "CreateTable(#{Common.haxe_string(table)}, {",
            "\t\t\tcolumns: [",
            *@attributes.flat_map { |attribute| create_table_items(attribute) },
            "\t\t\t]#{"," if @timestamps}",
            ("\t\t\ttimestamps: true" if @timestamps),
            "\t\t})",
          ].compact.join("\n")],
        }
      end

      def alter_table_plan(mode, raw_table, default_attributes: nil)
        table = table_name(raw_table)
        attrs = default_attributes ? Field.parse_all(default_attributes) : @attributes
        raise Error, "#{mode.capitalize} migrations require at least one attribute" if attrs.empty?
        validate_schema_alter!(mode, table, attrs) if @from_schema

        operations = attrs.flat_map do |attribute|
          case mode
          when "add"
            add_operations(table, attribute)
          when "remove"
            remove_operations(table, attribute)
          else
            raise Error, "Unsupported alter mode #{mode}"
          end
        end
        {
          table: table,
          mode: mode,
          operations: operations,
        }
      end

      def add_operations(table, field)
        return ["AddReference(#{reference_arguments(table, field)})"] if field.reference?

        lines = [add_column(table, field)]
        lines << "AddIndex(#{Common.haxe_string(table)}, #{Common.haxe_string(field.column)}, #{field.migration_index})" if field.index?
        lines
      end

      def remove_operations(table, field)
        up, down = if field.reference?
          ["RemoveReference(#{reference_arguments(table, field)})", "AddReference(#{reference_arguments(table, field)})"]
        else
          ["RemoveColumn(#{Common.haxe_string(table)}, #{Common.haxe_string(field.column)})", add_column(table, field)]
        end
        ["Reversible([#{up}], [#{down}])"]
      end

      def add_column(table, field)
        "AddColumn(#{Common.haxe_string(table)}, #{Common.haxe_string(field.column)}, #{field.migration_column})"
      end

      def reference_arguments(table, field)
        "#{Common.haxe_string(table)}, #{Common.haxe_string(field.column)}, #{field.migration_reference(target_table(field))}"
      end

      def create_table_items(field)
        name = Common.haxe_string(field.column)
        return ["\t\t\t\tReference(#{name}, #{field.migration_reference(target_table(field))}),"] if field.reference?

        lines = ["\t\t\t\tColumn(#{name}, #{field.migration_column}),"]
        lines << "\t\t\t\tIndex([#{name}], #{field.migration_index})," if field.index?
        lines
      end

      def render_migration(plan)
        metadata = [
          "\ttimestamp: #{Common.haxe_string(@timestamp)}",
          "\tversion: #{Common.haxe_string(@migration_version)}",
        ]
        unless @known_models.empty?
          metadata << "\tknownModels: [#{@known_models.map { |model| Common.haxe_string(model) }.join(", ")}]"
        end
        external_tables = effective_external_tables(plan)
        unless external_tables.empty?
          metadata << "\texternalTables: [#{external_tables.map { |table| Common.haxe_string(table) }.join(", ")}]"
        end
        metadata << "\tmodels: []" if @known_models.empty? && external_tables.empty?

        lines = [
          "package #{@package_name};",
          "",
          "import rails.migration.Migration;",
          "import rails.migration.MigrationOperation;",
          "import rails.migration.MigrationOperation.*;",
          "import rails.migration.MigrationOperation.CreateTableItem;",
          "",
          "// Generated by HXRuby::Generators::Migration.",
          "// Type safety: attributes are converted into typed MigrationOperation values",
          "// and the compiler lowers them to ordinary ActiveRecord migration calls.",
          "@:railsMigration({",
          metadata.join(",\n"),
          "})",
          "class #{@name} extends Migration {",
          "\tpublic static final operations:Array<MigrationOperation> = [",
        ]
        lines.concat(plan.fetch(:operations).map.with_index do |operation, index|
          suffix = index == plan.fetch(:operations).length - 1 ? "" : ","
          "\t\t#{operation}#{suffix}"
        end)
        lines << "\t];"
        lines << "}"
        lines << ""
        lines.join("\n")
      end

      def effective_external_tables(plan)
        return @external_tables if plan.fetch(:mode) == "create"
        return @external_tables unless @external_tables.empty?
        return [] unless @known_models.empty?
        return [] if @from_schema

        [plan.fetch(:table)]
      end

      def validate_schema_create!(table)
        return unless schema_table(table)

        raise Error, "--from-schema #{relative_schema_path} already contains table #{table.inspect}; schema-backed migration generation uses the current schema snapshot and does not translate historical create-table migrations."
      end

      def validate_schema_alter!(mode, table, attributes)
        table_info = schema_table(table)
        unless table_info
          raise Error, "--from-schema #{relative_schema_path} does not contain table #{table.inspect}; schema-backed migration generation uses the current db/schema.rb snapshot only."
        end

        columns = table_info.fetch(:columns).to_h { |column| [column.fetch(:name), column] }
        attributes.flat_map(&:columns).each do |column|
          exists = columns.key?(column)
          case mode
          when "add"
            if exists
              raise Error, "--from-schema #{relative_schema_path} already contains column #{column.inspect} on table #{table.inspect}; use a change migration or omit --from-schema for intentional historical migration work."
            end
          when "remove"
            unless exists
              raise Error, "--from-schema #{relative_schema_path} does not contain column #{column.inspect} on table #{table.inspect}; cannot generate a reversible remove migration from unknown current schema."
            end
          else
            raise Error, "Unsupported alter mode #{mode}"
          end
        end
      end

      def schema_table(table)
        schema_inventory.fetch(:tables).find { |entry| entry.fetch(:name) == table }
      end

      def schema_inventory
        # Only table and column names are read here, so a column type that Haxe
        # does not model (jsonb, uuid, binary) is no reason to stop.
        @schema_inventory ||= Adopt::SchemaParser.new(@schema_path, allow_dynamic: true).inventory
      rescue Error => error
        raise Error, "--from-schema #{error.message}"
      end

      def relative_schema_path
        Common.relative_path(@output_dir, @schema_path)
      end

      def validate_existing_migrations!(relative_path)
        haxe_path = File.expand_path(relative_path, @output_dir)
        scan_root = File.expand_path(@haxe_dir, @output_dir)
        if Dir.exist?(scan_root)
          Dir.glob(File.join(scan_root, "**", "*.hx")).each do |path|
            next if File.expand_path(path) == haxe_path

            content = File.read(path)
            raise Error, "Migration timestamp #{@timestamp} is already used by #{path}" if content.include?("timestamp: #{Common.haxe_string(@timestamp)}")
            if content.include?("className: #{Common.haxe_string(@name)}") || content.match?(/^class #{Regexp.escape(@name)} extends Migration\b/)
              raise Error, "Migration class #{@name} is already used by #{path}"
            end
          end
        end

        ruby_path = File.join(@output_dir, "db", "migrate", "#{@timestamp}_#{Common.file_name(@name)}.rb")
        # A generic overwrite flag does not prove that the user reviewed the
        # exact Rails-owned migration bytes or transferred their ownership.
        if File.exist?(ruby_path) && !Common.owned_file?(ruby_path, @output_dir)
          raise Error, "Refusing to generate migration because db/migrate/#{@timestamp}_#{Common.file_name(@name)}.rb already exists and is not RailsHx-owned."
        end

        Dir.glob(File.join(@output_dir, "db", "migrate", "*.rb")).sort.each do |path|
          next if File.expand_path(path) == File.expand_path(ruby_path) && (@force || Common.owned_file?(path, @output_dir))

          basename = File.basename(path)
          if basename.start_with?("#{@timestamp}_")
            raise Error, "Migration timestamp #{@timestamp} is already used by #{Common.relative_path(@output_dir, path)}"
          end

          classes = File.read(path).scan(/^\s*class\s+([A-Z][A-Za-z0-9_:]*)\s*</).flatten
          if classes.include?(@name)
            raise Error, "Migration class #{@name} is already used by #{Common.relative_path(@output_dir, path)}"
          end
        end
      end

      # Rails writes the plural, so `CreateCategory` and `AddTitleToCategory` name
      # `categories`. A table that the app has already keeps its name.
      def table_name(raw_table)
        return @table if @table

        name = safe_table_name(raw_table, "table")
        plural = Inflections.pluralize(name)
        name == plural || app_table?(name) ? name : plural
      end

      def app_table?(name)
        return true if @external_tables.include?(name)

        schema = File.join(@output_dir, "db", "schema.rb")
        return true if File.file?(schema) && File.read(schema).match?(/^\s*create_table "#{name}"/)

        sources = Dir.glob(File.join(@output_dir, "{#{[@haxe_dir, *@target_dirs].uniq.join(",")}}", "**", "*.hx"))
        sources.any? { |path| File.read(path).match?(/(?:@:railsModel|\bCreateTable)\(\s*"#{name}"/) }
      end

      # The table of the model that a reference points at, when it is not the one
      # that Rails derives from the name of the reference.
      def target_table(field)
        source = Field.target_source(field, @output_dir, @target_dirs)
        table = source && ModelNames.table_of(source)
        table unless table == Inflections.pluralize(field.column)
      end

      def safe_table_name(value, label)
        safe = Common.file_name(value)
        raise Error, "#{label} must be a safe Rails table name" unless safe.match?(/\A[a-z][a-z0-9_]*\z/)

        safe
      end

      def class_name(value)
        value.to_s.split(/[_\-\s]/).reject(&:empty?).map { |part| part[0].upcase + part[1..] }.join
      end
    end
  end
end
