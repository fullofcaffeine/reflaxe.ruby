# frozen_string_literal: true

require "optparse"
require_relative "common"
require_relative "controller"
require_relative "field"
require_relative "migration"
require_relative "model_names"
require_relative "rails_app"
require_relative "scaffold_hotwire"
require_relative "scaffold_pages"
require_relative "scaffold_resource"
require_relative "scaffold_routes"
require_relative "scaffold_tests"
require_relative "test_adapter"

module HXRuby
  module Generators
    # A model with its migration, and the pages that `rails generate scaffold`
    # gives: the controller with seven actions, its views, routes and tests.
    class Scaffold
      BUILD_PATH = "build.hxml"
      HAXE_SOURCE_DIR = "src_haxe"
      MODELS_DIR = "src_haxe/models"
      # A migration that takes its columns from the model.
      MODELS_MIGRATION = /^\s*models:\s*\[\s*"/
      # Members of the model that the pages call. A field cannot have the same name.
      PAGE_MEMBERS = %w[build createBang destroyBang update].freeze

      def self.run(argv)
        new(parse(argv)).run
      end

      def self.parse(argv)
        options = {
          model: nil,
          output: ".",
          fields: "",
          validate: "",
          # nil: with pages when the app and the fields permit them.
          controller: nil,
          routes: "haxe",
          tests: true,
          test_adapter: "minitest",
          hotwire: false,
          rails_views: false,
          timestamp: nil,
          force: false,
        }
        OptionParser.new do |parser|
          parser.on("--model NAME") { |value| options[:model] = value }
          parser.on("--output PATH") { |value| options[:output] = value }
          parser.on("--fields FIELDS", "Comma-separated name:type fields, for example title:string!,price:decimal{10,2}") { |value| options[:fields] = value }
          parser.on("--validate FIELDS") { |value| options[:validate] = value }
          parser.on("--controller", "Require the pages, and stop when they cannot be written") { options[:controller] = true }
          parser.on("--skip-controller", "Generate only the model, its migration and its test") { options[:controller] = false }
          parser.on("--routes MODE", "Route mode: haxe, snippet, rails, or none") { |value| options[:routes] = value }
          parser.on("--test-adapter ADAPTER", "minitest, rspec, or auto") { |value| options[:test_adapter] = value }
          parser.on("--skip-tests") { options[:tests] = false }
          parser.on("--hotwire", "Generate a typed Rails/Turbo realtime resource contract") { options[:hotwire] = true }
          parser.on("--rails-views", Controller::RAILS_VIEWS_HELP) { options[:rails_views] = true }
          parser.on("--timestamp VALUE", "Rails migration timestamp (default: the current time, after every existing migration)") { |value| options[:timestamp] = value }
          parser.on("--force") { options[:force] = true }
        end.parse!(argv)
        # The Rails generator passes each `name:type` as its own argument.
        options[:attributes] = argv.dup
        raise Error, "Missing required argument --model" unless options[:model]

        options
      end

      def initialize(options)
        @output_dir = File.expand_path(options.fetch(:output))
        @names = ModelNames.new(options.fetch(:model), root: @output_dir)
        @model_name = @names.model
        @entries = Field.split_list(options.fetch(:fields)) + options.fetch(:attributes)
        @fields = Field.parse_all(@entries)
        @validations = Common.split_csv(options.fetch(:validate))
        @route_mode = validate_route_mode(options.fetch(:routes))
        @with_tests = options.fetch(:tests)
        @test_adapter = TestAdapter.resolve(options.fetch(:test_adapter), root: @output_dir)
        @force = options.fetch(:force)
        @requested_timestamp = options.fetch(:timestamp)
        @notices = []
        @with_pages = pages?(options.fetch(:controller))
        validate_hotwire_options! if options.fetch(:hotwire)
        @model_package = @names.package("models")
        @model_dir = @names.directory(MODELS_DIR)
        @migration_name = @names.migration
        validate_timestamp_option!
        @timestamps = timestamps?
        Field.reject_model_names!(@fields, timestamps: @timestamps)
        validate_fields!
        write = ->(path, content) { write(path, content) }
        @routes = ScaffoldRoutes.new(@names, root: @output_dir, mode: @route_mode, write: write)
        @resource = ScaffoldResource.new(@names, @fields, routes: @routes, root: @output_dir, model_dirs: [@model_dir, MODELS_DIR].uniq, model_source: render_model, rails_views: options.fetch(:rails_views))
        @rails_views = options.fetch(:rails_views)
        @tests = ScaffoldTests.new(@resource, adapter: @test_adapter)
        @hotwire = ScaffoldHotwire.new(@resource, root: @output_dir, write: write) if options.fetch(:hotwire)
      end

      # The model, migration, tests, controller and views are files of this
      # scaffold. The whole app shares `build.hxml` and the route files.
      # `hxruby:install` or the user wrote them, and they hold more than this
      # scaffold knows. The scaffold writes a shared file only when it is absent,
      # also with `--force`. To an existing route file it adds the new lines, and
      # for `build.hxml` it prints the lines to add.
      def run
        # Checked before the first write, so an error leaves the app as it was.
        migration = create_migration
        sources = scaffold_sources
        sources[migration_source_path] = render_model_migration unless migration
        assert_writable!(sources.keys + [migration_source_path])
        Common.assert_views_free!(@output_dir, [*@resource.templates, (@resource.row_template if @hotwire)].compact) if @with_pages && @rails_views

        sources.each { |path, content| write(path, content) }
        migration&.run
        write_target_interfaces
        if @with_pages
          @wrote_app_routes = @routes.run
          @notices.concat(@routes.notices)
        end
        if @hotwire
          @hotwire.write_export_build
          @notices.concat(@hotwire.notices)
        end
        write_entrypoint
        explain_missing_timestamps
        explain_pages if @with_pages
        @notices.concat(Field.missing_target_notices(@fields, @output_dir, [@model_dir, MODELS_DIR], @model_package, own_model: @model_name))
        @notices.each { |notice| puts "[rails:scaffold] #{notice}" }
      end

      private

      # The path and the text of each file that belongs to this scaffold only.
      def scaffold_sources
        sources = { "#{@model_dir}/#{@model_name}.hx" => render_model }
        sources[@tests.model_path] = @tests.render_model if @with_tests
        return sources unless @with_pages

        pages = ScaffoldPages.new(@resource, hotwire: @hotwire)
        sources.merge!(pages.sources)
        sources[@tests.request_path] = @tests.render_request if @with_tests
        sources.merge!(@hotwire.sources(pages.row_lines, tests: @with_tests)) if @hotwire
        sources
      end

      # Collects every file that a write would refuse, so one error names them
      # all and no file is written.
      def assert_writable!(paths)
        return if @force

        manifest = Common.read_manifest(@output_dir)
        conflicts = paths.uniq.filter_map do |relative|
          path = File.join(@output_dir, relative)
          next unless File.exist?(path)

          entry = Common.manifest_entry(manifest, @output_dir, path)
          if entry
            "Refusing to overwrite modified RailsHx output #{path}." unless Common.manifest_checksum_matches?(entry, path)
          elsif !Common.generated_header?(path)
            "Refusing to overwrite non-RailsHx-owned file #{path}."
          end
        end
        return if conflicts.empty?

        raise Error, [
          "The scaffold stopped before it wrote a file. #{conflicts.length} file(s) are not as RailsHx wrote them:",
          *conflicts.map { |conflict| "  #{conflict}" },
          "Move your files aside to get the new ones, or run again with --force to replace them.",
        ].join("\n")
      end

      # Without `--controller` or `--skip-controller`, the scaffold writes the
      # pages when it can. Earlier releases wrote only the model then, so a
      # command that gave a model still does.
      def pages?(requested)
        return false if requested == false

        reason = no_pages_reason
        return true unless reason
        raise Error, "The scaffold cannot write the controller and its pages: #{reason} Or use --skip-controller." if requested

        @notices << "Wrote no controller and no pages: #{reason}"
        false
      end

      def no_pages_reason
        return "the form needs at least one field. Add a field such as title:string." if @fields.empty?
        if RailsApp.api_only?(@output_dir)
          return "this app is API-only (config.api_only), and pages need views, cookies and a session. Write a JSON controller with `bin/rails generate hxruby:controller`."
        end

        taken = (@fields.map(&:name) & PAGE_MEMBERS).first
        return "the field name #{taken.inspect} is a model function that the pages call. Use another name, for example #{"#{taken}_value".inspect}." if taken

        required = @fields.find { |field| !field.nullable? && (field.json? || field.polymorphic?) }
        "the form has no input for #{required.name}, so it could not save a new record. Write the field without `!`." if required
      end

      def validate_hotwire_options!
        raise Error, "--hotwire requires --controller so generated create/index actions own the broadcast and subscription" unless @with_pages
        if @with_tests && @test_adapter != "rails.minitest"
          raise Error, "--hotwire generated broadcast tests currently require --test-adapter minitest; use --skip-tests for an RSpec-owned test seam"
        end
      end

      def validate_fields!
        @validations.each do |name|
          field = @fields.find { |candidate| candidate.name == name }
          raise Error, "--validate names #{name}, which is not one of the fields" unless field
          raise Error, "--validate cannot check the reference #{name}. Write #{name}:references! to require it." if field.reference?
        end
      end

      # What the user must know before the first visit of the pages.
      def explain_pages
        without_id = @resource.references.reject(&:id?)
        without_id.each do |row|
          @notices << "The form needs the id of #{row.target}. Add `@:railsColumn({primaryKey: true}) public var id:Int;` to #{row.ref}."
        end
        @notices.concat(@resource.left_out_notices)
        @notices.concat(@tests.notices) if @with_tests
        old_view = File.join(@resource.views_dir, "CreateView.hx")
        @notices << "No action uses #{old_view} now. You can delete it." if File.file?(File.join(@output_dir, old_view))
        @notices << "Next: bundle exec rake hxruby:compile, bin/rails db:migrate, then open #{@routes.path}." unless @route_mode == "none"
      end

      # The interface of each polymorphic reference that the app does not have yet.
      def write_target_interfaces
        @fields.select(&:polymorphic?).each do |field|
          write_shared("#{@model_dir}/#{field.target}.hx", field.target_interface_source(@model_package))
        end
      end

      def validate_timestamp_option!
        return if @requested_timestamp.nil? || @requested_timestamp.match?(Common::MIGRATION_TIMESTAMP_PATTERN)

        raise Error, "--timestamp must be a 14-digit Rails migration timestamp"
      end

      # A new table has timestamps, as in Rails. The table of an earlier release
      # has none, and a database can have run its migration. A second run then
      # keeps both sources without them.
      def timestamps?
        source = File.join(@output_dir, migration_source_path)
        return true unless File.file?(source)

        migration = File.read(source)
        return true if migration.match?(/^\s*timestamps:\s*true\b/)

        model = File.join(@output_dir, @model_dir, "#{@model_name}.hx")
        migration.match?(MODELS_MIGRATION) && File.file?(model) && File.read(model).include?("@:railsTimestamps")
      end

      def explain_missing_timestamps
        return if @timestamps

        @notices << "The table #{@names.table} has no timestamps: an earlier release made its migration, and a database can have run it. " \
          "To add them, write a migration with AddTimestamps(#{Common.haxe_string(@names.table)}, {nullable: true}), and add @:railsTimestamps, createdAt and updatedAt to #{@model_name}."
      end

      def migration_source_path
        "#{HAXE_SOURCE_DIR}/migrations/#{@migration_name}.hx"
      end

      # The version of the scaffold migration. Rails raises on two migrations
      # with one version, so each scaffold needs its own.
      #
      # - `--timestamp` is the caller's choice. A value another migration has
      #   is an error.
      # - A second run of the same scaffold keeps the version its migration
      #   source has. Rails may have applied that version already.
      # - A new migration gets the current time, or the highest existing
      #   version plus one (`Common.next_migration_timestamp`).
      def migration_timestamp
        @migration_timestamp ||= begin
          source = File.join(@output_dir, migration_source_path)
          others = other_migration_timestamps(source)
          if @requested_timestamp
            raise Error, "Migration timestamp #{@requested_timestamp} is already used by another migration of this app" if others.include?(@requested_timestamp)

            @requested_timestamp
          else
            existing = File.file?(source) ? File.read(source)[/\btimestamp:\s*"([0-9]{14})"/, 1] : nil
            existing && !others.include?(existing) ? existing : Common.next_migration_timestamp(@output_dir, [HAXE_SOURCE_DIR])
          end
        end
      end

      # The versions of all migrations except this scaffold's own source and
      # the Ruby file the compiler writes from it.
      def other_migration_timestamps(own_source)
        own_ruby = /\A[0-9]{14}_#{Regexp.escape(Common.file_name(@migration_name))}\.rb\z/
        ruby = Dir.glob(File.join(@output_dir, "db", "migrate", "*.rb")).reject { |path| File.basename(path).match?(own_ruby) }
        haxe = Dir.glob(File.join(@output_dir, HAXE_SOURCE_DIR, "**", "*.hx")).reject { |path| File.expand_path(path) == own_source }
        ruby.filter_map { |path| File.basename(path)[/\A([0-9]{14})_/, 1] } + haxe.flat_map { |path| File.read(path).scan(/\btimestamp:\s*"([0-9]{14})"/).flatten }
      end

      def validate_route_mode(value)
        mode = value.to_s
        return mode if %w[haxe snippet rails none].include?(mode)

        raise Error, "Invalid --routes #{value.inspect}. Expected haxe, snippet, rails, or none."
      end

      # Writes `build.hxml` for a scaffold in an empty directory. An app that has
      # a build keeps it: it has the compiler library, the output directory and
      # the compiler macros.
      def write_entrypoint
        build_path = File.join(@output_dir, BUILD_PATH)
        return write(BUILD_PATH, render_build) unless shared_file?(build_path)

        explain_kept_entrypoint(build_path, main_source_path(build_path))
      end

      # The build of an app from an older version can have a main class instead of
      # `AppSources.include`. Then Haxe compiles a new class only when the main
      # class imports it. Nothing fails without that: the compile passes and
      # writes no Rails file for the class. Print the imports that are missing.
      def explain_kept_entrypoint(build_path, main_path)
        build = File.read(build_path)
        main = main_path && File.file?(main_path) ? File.read(main_path) : ""
        missing = scaffold_class_refs.reject do |ref|
          main.match?(/\b#{Regexp.escape(ref)}\b/) || build_includes?(build, ref)
        end
        if missing.empty?
          @notices << "Kept the existing #{BUILD_PATH}. The build already compiles the new classes."
          return
        end

        main_label = main_path ? Common.relative_path(@output_dir, main_path) : "the main class of #{BUILD_PATH}"
        @notices << "Kept the existing #{BUILD_PATH} and #{main_label}. The build does not compile these new classes yet. Add these lines to #{main_label}:"
        missing.each { |ref| @notices << "  import #{ref};" }
        @notices << "Without them the compile passes, but it writes no Rails file for these classes."
        @notices << "Or let the build compile each class: add `--macro reflaxe.ruby.AppSources.include(\"#{HAXE_SOURCE_DIR}\", [\"client\", \"tools\"])` to #{BUILD_PATH}."
      end

      def scaffold_class_refs
        [
          (@routes.controller_ref if @with_pages),
          "migrations.#{@migration_name}",
          model_ref,
          ("routes.AppRoutes" if @wrote_app_routes),
          (@tests.model_ref if @with_tests),
          (@tests.request_ref if @with_pages && @with_tests),
          (@hotwire.test_ref if @hotwire && @with_tests),
        ].compact
      end

      # True when the build covers the class with `AppSources.include("src_haxe")`
      # or `include("pkg")`. Both are recursive, so a parent package is enough.
      def build_includes?(build, class_ref)
        packages = class_ref.split(".")[0...-1]
        build.each_line.any? do |line|
          next false if line.lstrip.start_with?("#")

          sources = line.match(/AppSources\.include\(\s*["']([^"']+)["'](.*)/)
          if sources
            left_out = sources[2].scan(/["']([^"']+)["']/).flatten
            next sources[1].chomp("/") == HAXE_SOURCE_DIR && packages.first != "test_haxe" && !left_out.include?(packages.first)
          end

          match = line.match(/include\(\s*["']([^"']+)["']/)
          match && (packages.join(".") == match[1] || packages.join(".").start_with?("#{match[1]}."))
        end
      end

      # Finds the source file of the `-main` class through the class paths of
      # the build. Returns nil when the build names no main class or the file
      # is somewhere this lookup does not see (a library, another hxml).
      def main_source_path(build_path)
        lines = File.read(build_path).each_line.map(&:strip).reject { |line| line.start_with?("#") }
        main_class = lines.filter_map { |line| line[/\A--?main\s+(\S+)/, 1] }.first
        return nil unless main_class

        class_paths = lines.filter_map { |line| line[/\A(?:-cp|-p|--class-path)\s+(.+)\z/, 1] }
        relative = "#{main_class.tr(".", "/")}.hx"
        [*class_paths, "."].map { |class_path| File.expand_path(File.join(class_path, relative), @output_dir) }
          .find { |candidate| File.file?(candidate) && candidate.start_with?("#{@output_dir}#{File::SEPARATOR}") }
      end

      def shared_file?(path)
        File.exist?(path) || File.symlink?(path)
      end

      # Writes an app-wide file only when it is absent. Returns false when the
      # existing file was kept.
      def write_shared(relative_path, content)
        return false if shared_file?(File.join(@output_dir, relative_path))

        write(relative_path, content)
        true
      end

      def model_ref
        "#{@model_package}.#{@model_name}"
      end

      def write(relative_path, content)
        Common.write_file(
          File.join(@output_dir, relative_path),
          content,
          force: @force,
          root: @output_dir,
          kind: generator_kind(relative_path),
          source: "hxruby:scaffold"
        )
      end

      def generator_kind(relative_path)
        case relative_path
        when /\Asrc_haxe\/controllers\//
          "haxe_controller_source"
        when /\Asrc_haxe\/migrations\//
          "haxe_migration_source"
        when /\Atest_haxe\//
          "haxe_test_source"
        when /\Asrc_haxe\//
          "haxe_source"
        when BUILD_PATH, ScaffoldHotwire::BUILD_PATH
          "haxe_build"
        else
          "scaffold"
        end
      end

      def render_model
        [
          "package #{@model_package};",
          "",
          "@:railsModel(\"#{@names.table}\")",
          ("@:railsTimestamps" if @timestamps),
          "class #{@model_name} extends rails.active_record.Base<#{@model_name}> {",
          Field::ID_LINE,
          *@fields.flat_map { |field| model_field_lines(field) },
          *(["", *Field.timestamp_lines] if @timestamps),
          "}",
          *@fields.flat_map { |field| field.declared_types(@model_name) },
          "",
        ].compact.join("\n")
      end

      # A plain column is one line.
      def model_field_lines(field)
        lines = field.model_lines(@model_name, explicit_nullable: false)
        lines = field.reference? ? ["", *lines] : [lines.join(" ")]
        validations = validations(field)
        lines.insert(field.reference? ? 1 : 0, "@:validates({#{validations.join(", ")}})") if validations.any?
        lines.map { |line| line.empty? ? line : "\t#{line}" }
      end

      # The form shows the message of a validation. Without one, the database
      # refuses the record and Rails answers with an error page. `@:belongsTo`
      # and `@:railsEnum` check a required value themselves.
      def validations(field)
        return [] if field.polymorphic?

        presence = !field.nullable? && !field.reference? && !field.enum? && !field.json? && field.type != "boolean"
        rules = []
        rules << "presence: true" if presence || @validations.include?(field.name)
        rules << "uniqueness: true" if field.unique?
        rules << "allowNil: true" if field.unique? && rules.length == 1 && field.nullable?
        rules
      end

      # The migration lists its columns itself. With `models: [...]` it would
      # follow every later change of the model, and a later `AddColumn` of a new
      # field would then add the column a second time in a new database.
      #
      # A second run keeps the `models` form of a migration that an earlier
      # release wrote. Returns nil for that form.
      def create_migration
        timestamp = migration_timestamp
        source = File.join(@output_dir, migration_source_path)
        return nil if File.file?(source) && File.read(source).match?(MODELS_MIGRATION)

        Migration.new(
          Migration.parse([
            @migration_name,
            *@entries,
            "--output", @output_dir,
            "--timestamp", timestamp,
            "--migration-version", migration_version(source),
            "--known-models", model_ref,
            ("--force" if @force),
          ].compact).merge(timestamps: @timestamps, owner: "hxruby:scaffold", table: @names.table, target_dirs: [@model_dir, MODELS_DIR])
        ).prepare
      end

      def render_model_migration
        [
          "package migrations;",
          "",
          "import #{model_ref};",
          "import rails.migration.Migration;",
          "",
          "@:railsMigration({",
          "\ttimestamp: #{Common.haxe_string(migration_timestamp)},",
          "\tmodels: [\"#{model_ref}\"]",
          "})",
          "class #{@migration_name} extends Migration {",
          "\tstatic final model:Class<#{@model_name}> = #{@model_name};",
          "}",
          "",
        ].join("\n")
      end

      # A second run keeps the version of the migration. A database can have run it.
      def migration_version(source)
        (File.read(source)[/\bversion:\s*"([0-9.]+)"/, 1] if File.file?(source)) || RailsApp.migration_version(@output_dir)
      end

      def render_build
        [
          "-D reflaxe_runtime",
          "-D reflaxe_ruby_rails",
          "-cp src_haxe",
          ("-cp ." if @with_tests),
          "--macro reflaxe.ruby.AppSources.include(\"src_haxe\", [\"client\", \"tools\"])",
          ("--macro include(\"test_haxe\")" if @with_tests),
          "",
        ].compact.join("\n")
      end
    end
  end
end
