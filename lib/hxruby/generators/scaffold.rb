# frozen_string_literal: true

require "optparse"
require_relative "common"
require_relative "controller"
require_relative "field"
require_relative "migration"
require_relative "model_names"
require_relative "test_adapter"

module HXRuby
  module Generators
    class Scaffold
      BUILD_PATH = "build.hxml"
      APP_ROUTES_PATH = "src_haxe/routes/AppRoutes.hx"
      ROUTES_EXTERN_PATH = "src_haxe/routes/Routes.hx"
      HAXE_SOURCE_DIR = "src_haxe"
      MODELS_DIR = "src_haxe/models"
      HOTWIRE_HOOKS_BUILD_PATH = "hotwire-hooks.hxml"
      # A migration that takes its columns from the model.
      MODELS_MIGRATION = /^\s*models:\s*\[\s*"/

      def self.run(argv)
        new(parse(argv)).run
      end

      def self.parse(argv)
        options = {
          model: nil,
          output: ".",
          fields: "",
          validate: "",
          controller: false,
          routes: "haxe",
          tests: true,
          test_adapter: "minitest",
          hotwire: false,
          timestamp: nil,
          force: false,
        }
        OptionParser.new do |parser|
          parser.on("--model NAME") { |value| options[:model] = value }
          parser.on("--output PATH") { |value| options[:output] = value }
          parser.on("--fields FIELDS", "Comma-separated name:type fields, for example title:string!,price:decimal{10,2}") { |value| options[:fields] = value }
          parser.on("--validate FIELDS") { |value| options[:validate] = value }
          parser.on("--controller") { options[:controller] = true }
          parser.on("--routes MODE", "Route mode: haxe, snippet, rails, or none") { |value| options[:routes] = value }
          parser.on("--test-adapter ADAPTER", "minitest, rspec, or auto") { |value| options[:test_adapter] = value }
          parser.on("--skip-tests") { options[:tests] = false }
          parser.on("--hotwire", "Generate a typed Rails/Turbo realtime resource contract") { options[:hotwire] = true }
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
        @with_controller = options.fetch(:controller)
        @route_mode = validate_route_mode(options.fetch(:routes))
        @with_tests = options.fetch(:tests)
        @test_adapter = TestAdapter.resolve(options.fetch(:test_adapter), root: @output_dir)
        @with_hotwire = options.fetch(:hotwire)
        @force = options.fetch(:force)
        @requested_timestamp = options.fetch(:timestamp)
        @model_package = @names.package("models")
        @model_dir = @names.directory(MODELS_DIR)
        @controller_name = @names.controller
        @migration_name = @names.migration
        @resource_name = @names.resource
        # The views and the hooks of a namespaced model, such as `views.admin.categories`.
        @views_package = "#{@names.package("views")}.#{@names.collection}"
        @views_path = [*@names.namespace, @names.collection].join("/")
        @shared_package = @names.package("shared")
        @tools_package = @names.package("tools")
        validate_hotwire_options!
        validate_timestamp_option!
        @timestamps = timestamps?
        Field.reject_model_names!(@fields, timestamps: @timestamps)
        validate_validation_fields!
      end

      # The model, migration, test, controller and view sources are new files
      # of this scaffold. `build.hxml`, `AppRoutes.hx` and `Routes.hx` are shared by the whole app: `hxruby:install` or the user
      # wrote them, and they hold more than this scaffold knows (the compiler
      # library and macros, the starter references, the other routes). The
      # scaffold writes a shared file only when it is absent and never
      # replaces one, also with `--force`. For each kept file it prints the
      # lines that connect the new classes.
      def run
        @notices = []
        # Checked before the first write: a `--timestamp` that another migration
        # has stops the scaffold with no file written.
        migration = create_migration
        write("#{@model_dir}/#{@model_name}.hx", render_model)
        write_target_interfaces
        migration ? migration.run : write(migration_source_path, render_model_migration)
        write_route_files
        write("#{@names.directory("test_haxe/models")}/#{scaffold_test_class}.hx", render_model_test) if @with_tests
        write_entrypoint
        write_controller if @with_controller
        write_hotwire_files if @with_hotwire
        explain_missing_timestamps
        @notices.concat(Field.missing_target_notices(@fields, @output_dir, [@model_dir, MODELS_DIR], @model_package, own_model: @model_name))
        @notices.each { |notice| puts "[rails:scaffold] #{notice}" }
      end

      private

      def validate_hotwire_options!
        return unless @with_hotwire

        raise Error, "--hotwire requires --controller so generated create/index actions own the broadcast and subscription" unless @with_controller
        if @with_tests && @test_adapter != "rails.minitest"
          raise Error, "--hotwire generated broadcast tests currently require --test-adapter minitest; use --skip-tests for an RSpec-owned test seam"
        end
      end

      def validate_validation_fields!
        raise Error, "--controller needs at least one field for its create action. Add a field such as title:string." if @with_controller && @fields.empty?

        @validations.each do |name|
          field = @fields.find { |candidate| candidate.name == name }
          raise Error, "--validate names #{name}, which is not one of the fields" unless field
          raise Error, "--validate cannot check the reference #{name}. Write #{name}:references! to require it." if field.reference?
        end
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

      def write_route_files
        case @route_mode
        when "haxe"
          write_app_routes if @with_controller
          write_shared(ROUTES_EXTERN_PATH, render_routes_placeholder)
        when "rails"
          if !write_shared(ROUTES_EXTERN_PATH, render_routes) && @with_controller
            helper = "#{route_method_prefix}Path"
            unless File.read(File.join(@output_dir, ROUTES_EXTERN_PATH)).include?(helper)
              @notices << "Kept the existing #{ROUTES_EXTERN_PATH}. #{@controller_name} needs Routes.#{helper}(): add `#{rails_route_line}` to config/routes.rb, then run `bundle exec rake hxruby:gen:routes`."
            end
          end
        when "snippet"
          write_shared(ROUTES_EXTERN_PATH, render_routes_placeholder)
          write("docs/railshx/routes_snippet.md", render_routes_snippet)
        when "none"
          # The caller owns route setup elsewhere.
        end
      end

      # `AppRoutes.hx` emits the whole `config/routes.rb`. An existing source
      # has the other routes of the app, and a Rails-owned `config/routes.rb`
      # cannot be replaced by the compile, so both cases get the route line to
      # add and no file.
      def write_app_routes
        path = File.join(@output_dir, APP_ROUTES_PATH)
        if shared_file?(path)
          return if File.read(path).include?(haxe_route_line)

          @notices << "Kept the existing #{APP_ROUTES_PATH}. Add `import #{controller_ref};` and `import #{model_ref};` to it, and this line to its `routes` block: #{haxe_route_line}"
          return
        end

        rails_routes = File.join(@output_dir, "config", "routes.rb")
        if shared_file?(rails_routes) && !Common.owned_file?(rails_routes, @output_dir)
          @notices << "config/routes.rb is Rails-owned, so no Haxe route source was written. Add `#{rails_route_line}` to config/routes.rb, then run `bundle exec rake hxruby:gen:routes`."
          return
        end

        write(APP_ROUTES_PATH, render_app_routes)
        @wrote_app_routes = true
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
          (controller_ref if @with_controller),
          "migrations.#{@migration_name}",
          model_ref,
          ("routes.AppRoutes" if @wrote_app_routes),
          ("#{@names.package("test_haxe.models")}.#{scaffold_test_class}" if @with_tests),
          ("#{@names.package("test_haxe.controllers")}.#{hotwire_test_class}" if @with_hotwire && @with_tests),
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

      def controller_ref
        "#{@names.package("controllers")}.#{@controller_name}"
      end

      def haxe_route_line
        @names.namespace.reverse.reduce("resources(#{@model_name}, #{@controller_name}, {only: [index, create]});") do |route, part|
          "namespace(#{Common.haxe_string(part)}, { #{route} });"
        end
      end

      def rails_route_line
        @names.namespace.reverse.reduce("resources :#{@names.collection}, only: [:index, :create]") do |route, part|
          "namespace(:#{part}) { #{route} }"
        end
      end

      def route_method_prefix
        Common.haxe_method_name(@names.collection_route)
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
        when /\Asrc_haxe\/migrations\//
          "haxe_migration_source"
        when /\Atest_haxe\//
          "haxe_test_source"
        when /\Asrc_haxe\//
          "haxe_source"
        when BUILD_PATH, HOTWIRE_HOOKS_BUILD_PATH
          "haxe_build"
        else
          "scaffold"
        end
      end

      def render_model
        lines = [
          "package #{@model_package};",
          "",
          "@:railsModel(\"#{@names.table}\")",
          ("@:railsTimestamps" if @timestamps),
          "class #{@model_name} extends rails.active_record.Base<#{@model_name}> {",
        ].compact
        @fields.each { |field| lines.concat(model_field_lines(field)) }
        @validations.each do |field_name|
          type = @fields.find { |field| field.name == field_name }.haxe_type(@model_name)
          lines << ""
          lines << "\t@:validates({presence: true})"
          lines << "\tpublic var #{field_name}Validation:rails.ActiveRecord.Validation<#{type}>;"
        end
        lines.concat(["", *Field.timestamp_lines]) if @timestamps
        lines << "}"
        lines.concat(@fields.flat_map { |field| field.json_typedef(@model_name) })
        lines << ""
        lines.join("\n")
      end

      # A plain column is one line, as in earlier releases of the scaffold.
      def model_field_lines(field)
        lines = field.model_lines(@model_name, explicit_nullable: false)
        lines = field.reference? ? ["", *lines] : [lines.join(" ")]
        lines.map { |line| line.empty? ? line : "\t#{line}" }
      end

      def write_controller
        Controller.run([
          [*@names.namespace, @controller_name].join("::"),
          "index",
          "create",
          "--output", @output_dir,
          "--model", @names.ruby_class,
          "--fields", @fields.flat_map(&:haxe_columns).join(","),
          "--routes", @route_mode,
          "--templates",
          ("--force" if @force),
        ].compact, hotwire: @with_hotwire)
      end

      def write_hotwire_files
        write("#{@names.directory("src_haxe/shared")}/#{hotwire_hooks_class}.hx", render_hotwire_hooks)
        write("#{@names.directory("src_haxe/shared")}/#{hotwire_contract_class}.hx", render_hotwire_contract)
        write("src_haxe/views/#{@views_path}/#{hotwire_row_view_class}.hx", render_hotwire_row_view)
        write("#{@names.directory("src_haxe/tools")}/Export#{@model_name}HotwireHooks.hx", render_hotwire_exporter)
        write_hotwire_export_build
        write("#{@names.directory("test_haxe/controllers")}/#{hotwire_test_class}.hx", render_hotwire_test) if @with_tests
      end

      def render_app_routes
        [
          "package routes;",
          "",
          "import #{controller_ref};",
          "import #{model_ref};",
          "import rails.macros.RoutesDsl.*;",
          "",
          "// The compiler writes config/routes.rb from this file. After a change, run",
          "// `bundle exec rake hxruby:gen:routes` to update the helpers in Routes.hx.",
          "@:railsRoutes",
          "class AppRoutes {",
          "\tstatic final routes = {",
          "\t\t#{haxe_route_line}",
          "\t};",
          "}",
          "",
        ].join("\n")
      end

      def render_routes
        method_prefix = route_method_prefix
        [
          "package routes;",
          "",
          "// Generated by HXRuby::Generators::Scaffold.",
          "//",
          "// Demonstrates: scaffolded Rails route helpers exposed as typed Haxe externs.",
          "// Type safety: Haxe checks helper names and arity before Ruby/Rails runs.",
          "// IntelliSense: editors should complete the scaffolded path/url helpers.",
          "// Ruby/Rails output: direct calls to Rails route helper methods.",
          '@:native("self")',
          "extern class Routes {",
          "\t@:native(\"#{@names.collection_route}_path\")",
          "\tpublic static function #{method_prefix}Path():String;",
          "",
          "\t@:native(\"#{@names.collection_route}_url\")",
          "\tpublic static function #{method_prefix}Url():String;",
          "",
          "}",
          "",
        ].join("\n")
      end

      def render_routes_placeholder
        [
          "package routes;",
          "",
          "// Route helpers are generated from Rails output.",
          "//",
          "// Run `bundle exec rake hxruby:routes MODE=#{@route_mode == "haxe" ? "haxe-owned" : "rails-owned"}`",
          "// after Rails can evaluate the generated routes.",
          '@:native("self")',
          "extern class Routes {",
          "\t// Generated route helpers will be written here.",
          "}",
          "",
        ].join("\n")
      end

      def render_routes_snippet
        [
          "# RailsHx Scaffold Routes Snippet",
          "",
          "This scaffold was generated with `--routes=snippet`, so RailsHx did not",
          "create a Haxe-owned `src_haxe/routes/AppRoutes.hx` file or mutate",
          "`config/routes.rb`.",
          "",
          "## Haxe-owned",
          "",
          "Create `src_haxe/routes/AppRoutes.hx`:",
          "",
          "```haxe",
          "package routes;",
          "",
          "import #{controller_ref};",
          "import #{model_ref};",
          "import rails.macros.RoutesDsl.*;",
          "",
          "@:railsRoutes",
          "class AppRoutes {",
          "\tstatic final routes = {",
          "\t\t#{haxe_route_line}",
          "\t};",
          "}",
          "```",
          "",
          "Then run `bundle exec rake hxruby:routes MODE=haxe-owned` after compile.",
          "",
          "## Rails-owned",
          "",
          "Add the route to `config/routes.rb` yourself:",
          "",
          "```ruby",
          rails_route_line,
          "```",
          "",
          "Then run `bundle exec rake hxruby:routes MODE=rails-owned`.",
          "",
        ].join("\n")
      end

      def render_model_test
        [
          "package #{@names.package("test_haxe.models")};",
          "",
          "import #{model_ref};",
          "import rails.test.Assert.*;",
          "import rails.test.Dsl.*;",
          "import rails.test.ModelTestCase;",
          "",
          "// The compiler writes this test below #{TestAdapter.output_root(@test_adapter)}.",
          TestAdapter.metadata_line(@test_adapter),
          "@:railsTest(\"#{scaffold_test_path}\")",
          "class #{scaffold_test_class} extends ModelTestCase {",
          "\t@:railsTests",
          "\tstatic function define():Void {",
          "\t\ttest(\"generated model relation is typed\", () -> {",
          "\t\t\tnotNil(#{@model_name}.all());",
          "\t\t});",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def scaffold_test_path
        "#{@names.directory("models")}/#{@resource_name}_haxe_#{TestAdapter.file_suffix(@test_adapter)}"
      end

      # Ruby test classes have no namespace: `AdminCategory` for `Admin::Category`.
      def test_subject
        @names.ruby_class.delete(":")
      end

      def scaffold_test_class
        "#{test_subject}#{TestAdapter.class_suffix(@test_adapter)}"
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

      def render_hotwire_hooks
        [
          "package #{@shared_package};",
          "",
          "/**",
          "\tBrowser-safe selectors for the generated #{@model_name} realtime resource.",
          "",
          "\tThe macro derives typed accessors shared by HHX, Haxe browser code,",
          "\tand Playwright without importing the server-only row template.",
          "**/",
          "@:hotwireHooks",
          "class #{hotwire_hooks_class} {",
          "\tstatic final stream:#{@model_name}HotwireStream = \"#{dom_name}\";",
          "\tstatic final target:#{@model_name}HotwireDomId = \"#{dom_name}_list\";",
          "\tstatic final ready:#{@model_name}HotwireSelector = \"turbo-cable-stream-source[connected]\";",
          "}",
          "",
          "abstract #{@model_name}HotwireStream(String) from String to String {}",
          "abstract #{@model_name}HotwireDomId(String) from String to String {}",
          "abstract #{@model_name}HotwireSelector(String) from String to String {}",
          "",
        ].join("\n")
      end

      def render_hotwire_contract
        [
          "package #{@shared_package};",
          "",
          "import #{model_ref};",
          "import rails.action_view.Template;",
          "import rails.turbo.TurboStreams;",
          "import #{@shared_package}.#{hotwire_hooks_class};",
          "import #{@views_package}.#{hotwire_row_view_class};",
          "import #{@views_package}.#{hotwire_row_view_class}.#{hotwire_row_locals};",
          "",
          "/**",
          "\tServer-side stream, target, template, and locals contract.",
          "",
          "\tGenerated controller actions call `broadcastCreated` only after",
          "\tActiveRecord confirms persistence; Rails receives an ordinary",
          "\tTurbo::StreamsChannel server-rendered partial broadcast.",
          "**/",
          "@:hotwireContract",
          "class #{hotwire_contract_class} {",
          "\tstatic final stream = #{hotwire_hooks_class}.streamName();",
          "\tstatic final target = #{hotwire_hooks_class}.targetId();",
          "\tstatic final row:Template<#{hotwire_row_locals}> = Template.of(#{hotwire_row_view_class});",
          "",
          "\tpublic static inline function rowLocals(#{@resource_name}:#{@model_name}):#{hotwire_row_locals} {",
          "\t\treturn {#{@resource_name}: #{@resource_name}};",
          "\t}",
          "",
          "\tpublic static inline function broadcastCreated(#{@resource_name}:#{@model_name}):Void {",
          "\t\tTurboStreams.broadcastPrependTo(streamName(), streamTarget(), rowTemplate(), rowLocals(#{@resource_name}));",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_hotwire_row_view
        value = @fields.flat_map(&:haxe_columns).first
        value_markup = value ? "<span>${#{@resource_name}.#{value}}</span>" : "<span>Generated #{@model_name} row</span>"
        [
          "package #{@views_package};",
          "",
          "import #{model_ref};",
          "import rails.action_view.HtmlNode;",
          "",
          "typedef #{hotwire_row_locals} = {",
          "\tvar #{@resource_name}:#{@model_name};",
          "}",
          "",
          "/** Typed row partial reused for initial render and Turbo broadcasts. */",
          "@:railsTemplate(\"#{@views_path}/_#{@resource_name}\")",
          "class #{hotwire_row_view_class} {",
          "\tpublic static function render(#{@resource_name}:#{@model_name}):HtmlNode {",
          "\t\treturn <li>#{value_markup}</li>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_hotwire_exporter
        [
          "package #{@tools_package};",
          "",
          "import haxe.Json;",
          "import #{@shared_package}.#{hotwire_hooks_class};",
          "import StringTools;",
          "import sys.FileSystem;",
          "import sys.io.File;",
          "",
          "/** Exports the macro-derived selectors consumed by Playwright. */",
          "class Export#{@model_name}HotwireHooks {",
          "\tpublic static function main():Void {",
          "\t\tif (!FileSystem.exists(\"test\")) FileSystem.createDirectory(\"test\");",
          "\t\tif (!FileSystem.exists(\"test/e2e\")) FileSystem.createDirectory(\"test/e2e\");",
          "\t\tfinal path = \"test/e2e/#{[*@names.namespace, @resource_name].join("_")}_hotwire_hooks.ts\";",
          "\t\tfinal owner = \"// Generated from #{@shared_package}.#{hotwire_hooks_class}; do not edit.\";",
          "\t\t// The exporter may refresh its own artifact, but must not take over",
          "\t\t// an app-owned Playwright module at the deterministic output path.",
          "\t\tif (FileSystem.exists(path) && !StringTools.startsWith(File.getContent(path), owner))",
          "\t\t\tthrow \"Refusing to overwrite non-RailsHx-owned Hotwire hook export \" + path;",
          "\t\tFile.saveContent(path, [",
          "\t\t\towner,",
          "\t\t\t\"export const #{@resource_name}Hotwire = {\",",
          "\t\t\t\"  stream: \" + Json.stringify(#{hotwire_hooks_class}.streamName()) + \",\",",
          "\t\t\t\"  target: \" + Json.stringify(#{hotwire_hooks_class}.targetSelector()) + \",\",",
          "\t\t\t\"  ready: \" + Json.stringify(#{hotwire_hooks_class}.readySelector()),",
          "\t\t\t\"} as const\",",
          "\t\t\t\"\",",
          "\t\t].join(\"\\n\"));",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      # `hotwire-hooks.hxml` is one file for all `--hotwire` scaffolds of the
      # app: `haxe hotwire-hooks.hxml` runs the exporter of each.
      #
      # - Absent: write it.
      # - It runs this exporter already: keep it.
      # - It is the unedited file of an earlier scaffold (the manifest
      #   checksum matches): add a `--next` block for this exporter.
      # - Anything else is the user's file. Keep it, also with `--force`, and
      #   print the block to add.
      def write_hotwire_export_build
        path = File.join(@output_dir, HOTWIRE_HOOKS_BUILD_PATH)
        unless shared_file?(path)
          write(HOTWIRE_HOOKS_BUILD_PATH, render_hotwire_export_build)
          return
        end

        existing = File.symlink?(path) ? nil : File.read(path)
        return if existing&.match?(/(?<![A-Za-z0-9_.])#{Regexp.escape(hotwire_exporter_class)}(?![A-Za-z0-9_])/)

        entry = existing && Common.manifest_entry(Common.read_manifest(@output_dir), @output_dir, path)
        if entry && Common.manifest_checksum_matches?(entry, path)
          merged = "#{hotwire_blocks_without_run(existing).rstrip}\n\n--next\n#{render_hotwire_export_build}"
          write(HOTWIRE_HOOKS_BUILD_PATH, merged)
          return
        end

        @notices << "Kept the existing #{HOTWIRE_HOOKS_BUILD_PATH}. It does not export the #{@model_name} hooks yet. Add these lines to the end of it:"
        ["--next", *render_hotwire_export_build.lines.map(&:chomp)].each { |line| @notices << "  #{line}" }
        if existing&.match?(/^\s*--run\b/)
          @notices << "First replace each `--run <class>` line of it with `--main <class>` and `--interp`: Haxe gives every line after `--run` to that program as an argument."
        end
      end

      # Older scaffolds wrote `--run <class>`. Haxe gives everything after
      # `--run` to the program, so a `--next` block after it never runs.
      # `--main <class>` with `--interp` is the same run without that rule.
      def hotwire_blocks_without_run(build)
        build.gsub(/^--run[ \t]+(\S+)[ \t]*$/) { "--main #{Regexp.last_match(1)}\n--interp" }
      end

      def render_hotwire_export_build
        [
          "-cp src_haxe",
          "-lib railshx.client",
          "--main #{hotwire_exporter_class}",
          "--interp",
          "",
        ].join("\n")
      end

      def render_hotwire_test
        [
          "package #{@names.package("test_haxe.controllers")};",
          "",
          "import rails.test.ActionCableAssert.assertBroadcasts;",
          "import rails.test.Dsl.*;",
          "import rails.test.ModelTestCase;",
          "import rails.turbo.TurboStreams;",
          "import #{@shared_package}.#{hotwire_contract_class};",
          "",
          "/**",
          "\tVerifies the generated stream through Rails' native ActionCable helper.",
          "\tController behavior and the assertion share the same typed contract.",
          "**/",
          "@:railsTest(\"#{@names.directory("controllers")}/#{@resource_name}_hotwire_haxe_test\")",
          "class #{hotwire_test_class} extends ModelTestCase {",
          "\t@:railsTests",
          "\tstatic function define():Void {",
          "\t\ttest(\"generated Hotwire stream broadcasts\", () -> {",
          "\t\t\tassertBroadcasts(#{hotwire_contract_class}.streamName(), 1, () -> {",
          "\t\t\t\tTurboStreams.broadcastRemoveTo(#{hotwire_contract_class}.streamName(), #{hotwire_contract_class}.streamTarget());",
          "\t\t\t});",
          "\t\t});",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      # The stream and the DOM id. A namespace keeps two resources apart.
      def dom_name
        [*@names.namespace, @names.collection].join("_")
      end

      def hotwire_hooks_class
        "#{@model_name}HotwireHooks"
      end

      def hotwire_exporter_class
        "#{@tools_package}.Export#{@model_name}HotwireHooks"
      end

      def hotwire_contract_class
        "#{@model_name}HotwireContract"
      end

      def hotwire_row_view_class
        "#{@model_name}RowView"
      end

      def hotwire_row_locals
        "#{@model_name}RowLocals"
      end

      def hotwire_test_class
        "#{test_subject}HotwireHaxeTest"
      end
    end
  end
end
