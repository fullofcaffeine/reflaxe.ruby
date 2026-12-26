# frozen_string_literal: true

require "optparse"
require "ripper"
require_relative "common"
require_relative "model_names"
require_relative "field"
require_relative "migration_adoption_dry_run"
require_relative "migration_inventory"
require_relative "migration_ownership_transfer"
require_relative "migration_rewrite_review"
require_relative "../rbs"

module HXRuby
  module Generators
    class Adopt
      # The generator never writes the metadata itself: it would hide a place that nobody reviewed.
      ALLOW_UNTYPED_NOTE = '// If a value can really have any type, write @:rubyAllowUntyped("reason") before the method.'

      def self.run(argv)
        new(parse(argv)).run
      end

      def self.parse(argv)
        options = {
          output: ".",
          package: "interop",
          services: [],
          service_sources: [],
          rbs_sources: [],
          yard_sources: [],
          templates: [],
          extension_sources: [],
          extension_modules: [],
          gems: [],
          schema: false,
          schema_models: [],
          from: nil,
          allow_dynamic: false,
          migrations: false,
          dry_run: false,
          transfer: false,
          recover: false,
          review_rewrite: false,
          candidate: nil,
          source_sha256: nil,
          haxe_sha256: nil,
          generated_ruby_sha256: nil,
          write: nil,
          locals: "",
          devise_hhx_views: false,
          force: false,
          discover: false,
        }
        OptionParser.new do |parser|
          parser.on("--output PATH") { |value| options[:output] = value }
          parser.on("--package NAME") { |value| options[:package] = value }
          parser.on("--service NAME") { |value| options[:services].concat(Common.split_csv(value)) }
          parser.on("--service-source PATH") { |value| options[:service_sources].concat(Common.split_csv(value)) }
          parser.on("--rbs PATH") { |value| options[:rbs_sources].concat(Common.split_csv(value)) }
          parser.on("--yard PATH") { |value| options[:yard_sources].concat(Common.split_csv(value)) }
          parser.on("--template PATH") { |value| options[:templates].concat(Common.split_csv(value)) }
          parser.on("--extension-source PATH") { |value| options[:extension_sources].concat(Common.split_csv(value)) }
          parser.on("--extension-module NAME") { |value| options[:extension_modules].concat(Common.split_csv(value)) }
          parser.on("--gem NAME") { |value| options[:gems].concat(Common.split_csv(value)) }
          parser.on("--schema") { options[:schema] = true }
          parser.on("--models LIST") { |value| options[:schema_models].concat(Common.split_csv(value)) }
          parser.on("--from PATH") { |value| options[:from] = value }
          parser.on("--allow-dynamic") { options[:allow_dynamic] = true }
          parser.on("--migrations") { options[:migrations] = true }
          parser.on("--dry-run") { options[:dry_run] = true }
          parser.on("--transfer") { options[:transfer] = true }
          parser.on("--recover") { options[:recover] = true }
          parser.on("--review-rewrite") { options[:review_rewrite] = true }
          parser.on("--candidate ID") { |value| options[:candidate] = value }
          parser.on("--source-sha256 DIGEST") { |value| options[:source_sha256] = value }
          parser.on("--haxe-sha256 DIGEST") { |value| options[:haxe_sha256] = value }
          parser.on("--generated-ruby-sha256 DIGEST") { |value| options[:generated_ruby_sha256] = value }
          parser.on("--write WHAT") { |value| options[:write] = value }
          parser.on("--locals FIELDS") { |value| options[:locals] = value }
          parser.on("--devise-hhx-views") { options[:devise_hhx_views] = true }
          parser.on("--force") { options[:force] = true }
          parser.on("--discover") { options[:discover] = true }
        end.parse!(argv)
        if options[:services].empty? && options[:service_sources].any?
          raise Error, "--service-source requires at least one explicit --service constant."
        end
        if options[:services].empty? && options[:rbs_sources].any?
          raise Error, "--rbs requires at least one explicit --service constant."
        end
        if options[:services].empty? && options[:yard_sources].any?
          raise Error, "--yard requires at least one explicit --service constant."
        end
        if options[:gems].any? && !options[:discover] && options[:write] != "contracts"
          raise Error, "--gem requires --discover or --write contracts."
        end
        if options[:write] && options[:write] != "contracts"
          raise Error, "--write only supports contracts for gem adoption."
        end
        if options[:schema_models].any? && !options[:schema]
          raise Error, "--models is only supported with --schema adoption."
        end
        if options[:schema] && !options[:discover] && options[:schema_models].empty?
          raise Error, "--schema requires --discover or --models ModelName[,OtherModel]."
        end
        validate_migration_transfer_options!(options)
        if options[:dry_run] && !options[:migrations]
          raise Error, "--dry-run is supported only with --migrations."
        end
        if options[:migrations] && options[:discover] && options[:dry_run]
          raise Error, "Choose one migration mode: --discover or --dry-run."
        end
        if options[:migrations] && migration_modes(options).count(true) > 1
          raise Error, "Choose one migration mode: --discover, --dry-run, --transfer, --recover, or --review-rewrite."
        end
        if options[:migrations] && migration_modes(options).none?
          raise Error, "--migrations requires --discover or --dry-run, --transfer or --recover after a reviewed dry-run, " \
            "or --review-rewrite for a transferred migration."
        end
        if options[:migrations] && options[:dry_run] && options[:from].to_s.empty?
          raise Error, "--migrations --dry-run requires --from db/migrate/<timestamp>_<name>.rb."
        end
        if options[:migrations] && options[:dry_run] && (
          options[:schema] || options[:services].any? || options[:templates].any? ||
          options[:service_sources].any? || options[:rbs_sources].any? || options[:yard_sources].any? ||
          options[:extension_sources].any? || options[:extension_modules].any? || options[:gems].any? ||
          options[:schema_models].any? || options[:allow_dynamic] || options[:write] ||
          !options[:locals].empty? || options[:devise_hhx_views] || options[:force] ||
          options[:package] != "interop"
        )
          raise Error,
            "Migration --dry-run accepts only --output, --migrations, --from, and --dry-run."
        end
        if !options[:discover] && options[:services].empty? && options[:templates].empty? && options[:extension_sources].empty? && options[:gems].empty? && !options[:schema] && !options[:migrations]
          raise Error, "Provide at least one --service, --template, or --extension-source boundary to adopt."
        end

        options
      end

      TRANSFER_DIGESTS = {
        candidate: "--candidate",
        source_sha256: "--source-sha256",
        haxe_sha256: "--haxe-sha256",
        generated_ruby_sha256: "--generated-ruby-sha256",
      }.freeze
      TRANSFER_OPTIONS = "--output, --migrations, --from, --transfer, --candidate, --source-sha256, --haxe-sha256, and --generated-ruby-sha256"

      # Ownership transfer and recovery replace Rails-owned bytes, so their
      # options are closed. `--force` is refused by name: a Boolean flag does
      # not prove which bytes were reviewed, and the transfer has no overwrite
      # policy for it to relax.
      def self.migration_modes(options)
        [options[:discover], options[:dry_run], options[:transfer], options[:recover], options[:review_rewrite]]
      end

      def self.validate_migration_transfer_options!(options)
        transfer = options[:transfer]
        recover = options[:recover]
        review = options[:review_rewrite]
        digests_given = TRANSFER_DIGESTS.keys.select { |key| options[key] }
        if (transfer || recover) && options[:force]
          raise Error,
            "Generic --force cannot bypass migration ownership transfer. A transfer needs the candidate and digests " \
              "of a reviewed dry-run, and recovery decides from its journal alone."
        end
        if review && options[:force]
          raise Error, "Generic --force has no meaning for --review-rewrite: the review writes no file, and only its digest accepts a rewrite."
        end
        if (transfer || recover || review) && !options[:migrations]
          mode = transfer ? "transfer" : (recover ? "recover" : "review-rewrite")
          raise Error, "--#{mode} is supported only with --migrations."
        end
        if !transfer && digests_given.any?
          flags = digests_given.map { |key| TRANSFER_DIGESTS.fetch(key) }
          raise Error, "#{flags.join(", ")} #{flags.length == 1 ? "is" : "are"} supported only with --migrations --transfer."
        end
        return unless transfer || recover || review
        return if migration_modes(options).count(true) > 1

        others = options[:schema] || options[:services].any? || options[:templates].any? ||
          options[:service_sources].any? || options[:rbs_sources].any? || options[:yard_sources].any? ||
          options[:extension_sources].any? || options[:extension_modules].any? || options[:gems].any? ||
          options[:schema_models].any? || options[:allow_dynamic] || options[:write] ||
          !options[:locals].empty? || options[:devise_hhx_views] || options[:package] != "interop"
        if recover
          raise Error, "Migration --recover accepts only --output, --migrations, and --recover." if others || options[:from]
          return
        end
        if review
          raise Error, "Migration --review-rewrite accepts only --output, --migrations, --from, and --review-rewrite." if others
          if options[:from].to_s.empty?
            raise Error, "--migrations --review-rewrite requires --from db/migrate/<timestamp>_<name>.rb, the transferred migration that RHX2025 names."
          end
          return
        end

        raise Error, "Migration --transfer accepts only #{TRANSFER_OPTIONS}." if others
        if options[:from].to_s.empty?
          raise Error, "--migrations --transfer requires --from db/migrate/<timestamp>_<name>.rb from the reviewed dry-run."
        end
        TRANSFER_DIGESTS.each do |key, flag|
          value = options[key].to_s
          next if value.match?(/\A[0-9a-f]{64}\z/)

          label = key == :candidate ? "candidate" : flag.delete_prefix("--")
          raise Error,
            "--migrations --transfer requires #{flag} with the 64-character lowercase #{label} value from the reviewed dry-run report."
        end
      end

      def initialize(options)
        @output_dir = File.expand_path(options.fetch(:output))
        @package_name = checked_package_name(options.fetch(:package))
        @services = options.fetch(:services).map { |service| checked_constant_path(service, "--service") }
        @service_sources = options.fetch(:service_sources)
        @rbs_sources = options.fetch(:rbs_sources)
        @yard_sources = options.fetch(:yard_sources)
        @templates = options.fetch(:templates).map { |template| checked_template_path(template) }
        @extension_sources = options.fetch(:extension_sources)
        @extension_modules = options.fetch(:extension_modules).map { |mod| checked_constant_path(mod, "--extension-module") }
        @gems = options.fetch(:gems).map { |gem_name| checked_gem_name(gem_name) }
        @schema = options.fetch(:schema)
        @schema_models = options.fetch(:schema_models).map { |model| checked_schema_model_name(model) }
        @schema_from = options.fetch(:from) || "db/schema.rb"
        @allow_dynamic = options.fetch(:allow_dynamic)
        @migrations = options.fetch(:migrations)
        @migration_from = options.fetch(:from)
        @dry_run = options.fetch(:dry_run)
        @transfer = options.fetch(:transfer)
        @recover = options.fetch(:recover)
        @review_rewrite = options.fetch(:review_rewrite)
        @transfer_review = {
          candidate_id: options.fetch(:candidate),
          source_sha256: options.fetch(:source_sha256),
          haxe_sha256: options.fetch(:haxe_sha256),
          generated_ruby_sha256: options.fetch(:generated_ruby_sha256),
        }
        @write_mode = options.fetch(:write)
        @locals = parse_locals(options.fetch(:locals))
        @devise_hhx_views = options.fetch(:devise_hhx_views)
        @force = options.fetch(:force)
        @discover = options.fetch(:discover)
      end

      def run
        discover_boundaries if @discover
        discover_gems if @discover && @gems.any?
        discover_schema if @discover && @schema
        discover_migrations if @discover && @migrations
        dry_run_migration if @dry_run && @migrations
        raise Error, "--pretend does not apply to --transfer and --recover. Use --dry-run to review a migration." if Common.pretend? && (@transfer || @recover)
        transfer_migration if @transfer && @migrations
        recover_migration_transfer if @recover && @migrations
        review_migration_rewrite if @review_rewrite && @migrations
        write_gem_contracts if @write_mode == "contracts"
        write_schema_models if @schema && @schema_models.any?
        @services.each { |service| write_service(service) }
        @templates.each { |template| write_template(template) }
        @extension_sources.each { |source| write_extension_contracts(source) }
      end

      private

      def discover_boundaries
        return if @gems.any? && @services.empty? && @templates.empty? && @extension_sources.empty?

        services = discover_services
        templates = discover_templates

        puts "[rails:adopt] Candidate Ruby constants:"
        services.each { |service| puts "  --service #{service}" }
        puts "  (none found)" if services.empty?

        puts "[rails:adopt] Candidate ERB templates:"
        templates.each { |template| puts "  --template #{template}" }
        puts "  (none found)" if templates.empty?
      end

      def discover_gems
        @gems.each do |gem_name|
          if devise_gem?(gem_name)
            print_devise_inventory(devise_inventory(gem_name))
            next
          end

          inventory = gem_inventory(gem_name)
          contracts = gem_service_contracts(inventory)
          puts "[rails:adopt:gem] #{inventory.fetch(:name)} #{inventory.fetch(:version)}"
          puts "  source files: #{inventory.fetch(:ruby_files).length}"
          if inventory.fetch(:constants).empty?
            puts "  constants: (none found)"
          else
            inventory.fetch(:constants).each { |constant| puts "  constant: #{constant}" }
          end
          strict_yard_constants = contracts.filter_map do |contract|
            contract.fetch(:constant_name) if contract.fetch(:source_kind, "ruby_source") == "yard"
          end
          if strict_yard_constants.empty?
            puts "  strict YARD contracts: (none found)"
          else
            strict_yard_constants.each { |constant| puts "  strict YARD contract: #{constant}" }
          end
          puts "  next: bin/rails generate hxruby:adopt --gem #{gem_name} --write contracts"
        end
      end

      def discover_services
        service_files = Dir.glob(File.join(@output_dir, "app", "{models,services,helpers,components}", "**", "*.rb"))
        service_files.map do |path|
          content = File.read(path)
          content.scan(/^\s*(?:class|module)\s+([A-Z][A-Za-z0-9_:]*)/).flatten
        end.flatten.uniq.sort
      end

      def discover_templates
        view_root = File.join(@output_dir, "app", "views")
        Dir.glob(File.join(view_root, "**", "*.html.erb")).map do |path|
          relative = path.delete_prefix("#{view_root}/")
          relative = relative.sub(/\.html\.erb\z/, "")
          dirname = File.dirname(relative)
          basename = File.basename(relative).sub(/\A_/, "")
          dirname == "." ? basename : File.join(dirname, basename)
        end.uniq.sort
      end

      def discover_schema
        inventory = schema_inventory
        puts "[rails:adopt:schema] #{relative_output_path(schema_path)}"
        inventory.fetch(:tables).each do |table|
          puts "  table: #{table.fetch(:name)} -> #{ModelNames.new(table.fetch(:model), root: @output_dir).haxe_path}"
          puts "    columns: #{table.fetch(:columns).count { |column| !column[:primary_key] }}"
          puts "    timestamps: #{table.fetch(:timestamps)}"
          table.fetch(:columns).each do |column|
            column.fetch(:review_notes).each { |note| puts "    review: #{note}" }
          end
          table.fetch(:indexes).each do |index|
            puts "    index: #{index.fetch(:columns).join(",")}#{index.fetch(:unique) ? " unique" : ""}"
          end
          table.fetch(:foreign_keys).each do |foreign_key|
            puts "    foreign_key: #{foreign_key.fetch(:column)} -> #{foreign_key.fetch(:to_table)}"
          end
          table.fetch(:review_notes).each { |note| puts "    review: #{note}" }
        end
        puts "  (no tables found)" if inventory.fetch(:tables).empty?
        puts "  next: bin/rails generate hxruby:adopt --schema --models #{inventory.fetch(:tables).map { |table| table.fetch(:model) }.join(",")}"
      end

      def discover_migrations
        inventory = migration_inventory
        puts "[rails:adopt:migrations] db/migrate"
        inventory.fetch(:files).each do |migration|
          classes = migration.fetch(:classes)
          class_label = classes.empty? ? "unknown" : classes.join(",")
          puts "  migration: #{migration.fetch(:timestamp) || "no_timestamp"} #{migration.fetch(:file)} class=#{class_label} owner=#{migration.fetch(:owner)} " \
            "sha256=#{migration.fetch(:sha256)} version=#{migration.fetch(:migration_version) || "unknown"} " \
            "transaction=#{migration.fetch(:transaction)} body=#{migration.fetch(:body_form)} " \
            "unsupported=#{migration.fetch(:first_unsupported)} comments=#{migration.fetch(:comment_count)}"
        end
        puts "  (no migrations found)" if inventory.fetch(:files).empty?
        inventory.fetch(:timestamp_collisions).each do |timestamp, files|
          puts "  collision: duplicate timestamp #{timestamp}: #{files.join(", ")}"
        end
        inventory.fetch(:class_collisions).each do |class_name, files|
          puts "  collision: duplicate class #{class_name}: #{files.join(", ")}"
        end
        puts "  next: prefer --schema adoption for current model contracts; Rails-owned historical migrations are not translated."
      end

      def dry_run_migration
        result = MigrationAdoptionDryRun.new(@output_dir).run(@migration_from)
        puts result.report
      end

      def transfer_migration
        puts MigrationOwnershipTransfer.new(@output_dir).run(@migration_from, **@transfer_review)
      end

      def recover_migration_transfer
        puts MigrationTransferRecovery.new(@output_dir).run
      end

      def review_migration_rewrite
        puts MigrationRewriteReview.new(@output_dir).run(@migration_from)
      end

      def parse_locals(raw)
        Field.split_list(raw).map do |entry|
          name, type = entry.split(":", 2).map(&:strip)
          raise Error, "Invalid local #{entry.inspect}. Expected name:Type." if name.to_s.empty? || type.to_s.empty?
          raise Error, "Invalid local name #{name.inspect}. Expected a safe Haxe field identifier." unless safe_haxe_identifier?(name)
          raise Error, "Invalid local type #{type.inspect}. Expected a safe Haxe type reference." unless safe_haxe_type?(type)

          { name: name, type: Field.local_type(name, type) }
        end
      end

      def write_service(native_name)
        haxe_class = native_name.split("::").last
        package = service_package(native_name)
        path = File.join(@output_dir, "src_haxe", Common.package_path(package), "#{haxe_class}.hx")
        write_owned(path, render_service(package, haxe_class, native_name, service_contract(native_name)), kind: "haxe_adopted_service")
      end

      def service_package(native_name)
        modules = native_name.split("::")[0...-1].map { |part| Common.file_name(part) }
        [@package_name, *modules].reject(&:empty?).join(".")
      end

      def render_service(package, haxe_class, native_name, contract = nil)
        if contract && contract.fetch(:source_kind, "ruby_source") == "rbs"
          return render_rbs_service(package, haxe_class, native_name, contract)
        end

        lines = [
          "package #{package};",
          "",
          "// Rails-owned Ruby constant adopted through a typed Haxe extern.",
        ]
        if contract
          lines += [
            "// Generated from #{contract.fetch(:source_label)}.",
          ]
          if contract.fetch(:source_kind, "ruby_source") == "rbs"
            lines += [
              "// Generated from deterministic RBS metadata.",
              "// Unsupported or incomplete signatures are omitted with review markers; no broad fallback type is synthesized.",
            ]
          elsif contract.fetch(:source_kind, "ruby_source") == "yard"
            lines += [
              "// Generated from deterministic YARD @param/@return tags without executing Ruby.",
              "// Unsupported or incomplete signatures are omitted with review markers; no broad fallback type is synthesized.",
            ]
          else
            lines += [
              "// Review required: Ruby source does not carry complete Haxe type metadata.",
              "// Replace Dynamic placeholders with precise types as this boundary stabilizes.",
              ALLOW_UNTYPED_NOTE,
            ]
          end
        else
          lines << "// Add method signatures here as the boundary stabilizes; keep raw Ruby out of Haxe app code."
        end
        lines += [
          "@:native(#{Common.haxe_string(native_name)})",
          "extern class #{haxe_class} {",
        ]
        if contract
          contract.fetch(:constructors).each { |method| lines.concat(render_service_method(method, :constructor)) }
          contract.fetch(:instance).each { |method| lines.concat(render_service_method(method, :instance)) }
          contract.fetch(:class_methods).each { |method| lines.concat(render_service_method(method, :class_method)) }
        end
        lines += [
          "}",
          "",
        ]
        lines.join("\n")
      end

      # RBS-backed adoption uses the RubyHx-wide renderer in source-order mode
      # so extracting the reusable pipeline cannot reorder an established app
      # contract or change its generated snapshot.
      def render_rbs_service(package, haxe_class, native_name, contract)
        HXRuby::Rbs::HaxeExternRenderer.new(
          contract: contract,
          package_name: package,
          native_name: native_name,
          haxe_class: haxe_class,
          canonical: false,
          header_lines: [
            "// Rails-owned Ruby constant adopted through a typed Haxe extern.",
            "// Generated from #{contract.fetch(:source_label)}.",
            "// Generated from deterministic RBS metadata.",
            "// Unsupported or incomplete signatures are omitted with review markers; no broad fallback type is synthesized.",
          ]
        ).render
      rescue HXRuby::Rbs::Error => error
        raise Error, error.message
      end

      def service_contract(native_name)
        return nil if @service_sources.empty? && @rbs_sources.empty? && @yard_sources.empty?

        # RBS is a formal signature source, so it wins over YARD when callers
        # explicitly provide both. YARD in turn wins over untyped Ruby-source
        # inference because its tags can prove precise argument/return types.
        contracts = rbs_contracts + yard_contracts + service_source_contracts
        contract = contracts.find { |candidate| candidate.fetch(:constant_name) == native_name }
        raise Error, "Service #{native_name} not found in --service-source/--rbs/--yard file(s)." unless contract

        contract
      end

      def service_source_contracts
        @service_source_contracts ||= @service_sources.flat_map do |source|
          source_path = checked_input_file(source, "--service-source")
          raise Error, "Service source does not exist: #{source}" unless File.file?(source_path)

          ServiceSourceParser.new(source_path, relative_output_path(source_path)).contracts
        end
      end

      def rbs_contracts
        @rbs_contracts ||= @rbs_sources.flat_map do |source|
          source_path = checked_input_file(source, "--rbs")
          raise Error, "RBS source does not exist: #{source}" unless File.file?(source_path)

          # Lexical containment is insufficient when an app-local path is a
          # symlink. Parse only the canonical file inside the canonical app
          # root, while preserving the app-relative path in generated docs.
          real_output = File.realpath(@output_dir)
          real_source = File.realpath(source_path)
          unless path_inside?(real_source, real_output)
            raise Error, "--rbs must resolve to a file inside the generator output/app root"
          end

          begin
            HXRuby::Rbs::SourceParser.new(real_source, relative_output_path(source_path)).contracts
          rescue HXRuby::Rbs::Error => error
            raise Error, error.message
          end
        end
      end

      def yard_contracts
        @yard_contracts ||= @yard_sources.flat_map do |source|
          source_path = checked_input_file(source, "--yard")
          raise Error, "YARD source does not exist: #{source}" unless File.file?(source_path)
          real_output = File.realpath(@output_dir)
          real_source = File.realpath(source_path)
          unless real_source == real_output || real_source.start_with?("#{real_output}#{File::SEPARATOR}")
            raise Error, "--yard must resolve to a file inside the generator output/app root"
          end

          YardSourceParser.new(real_source, relative_output_path(source_path)).contracts
        end
      end

      def render_service_method(method, kind)
        if method[:skip_reason]
          return [
            "\t// Review required: skipped #{method.fetch(:ruby_name)}: #{method.fetch(:skip_reason)}",
          ]
        end

        if method.fetch(:complex)
          return [
            "\t// TODO: #{method.fetch(:ruby_name)} uses splat, keyword, block, or post arguments and needs manual typing.",
          ]
        end

        args = method.fetch(:args).map do |arg|
          prefix = arg.fetch(:optional) ? "?" : ""
          "#{prefix}#{Common.haxe_identifier(Common.haxe_method_name(arg.fetch(:name)), fallback: "arg")}:#{arg.fetch(:type)}"
        end
        case kind
        when :constructor
          [
            "\t// #{method.fetch(:comment) { untyped_review_note(method, args_only: true) || "Inferred from Ruby initialize; tighten argument types after review." }}",
            "\tpublic function new(#{args.join(", ")}):Void;",
          ]
        when :class_method
          inferred_function_lines(method, "public static function", args)
        else
          inferred_function_lines(method, "public function", args)
        end
      end

      # Says which types the reviewer must find. The strict types check reports
      # each of these places, and the generator does not allow them itself: only
      # the person who reads the Ruby method knows if a precise type exists.
      def untyped_review_note(method, args_only: false)
        unknown = method.fetch(:args).select { |arg| arg.fetch(:type) == "Dynamic" }.map { |arg| "`#{arg.fetch(:name)}`" }
        unknown << "the return value" if !args_only && method.fetch(:return_type, "Dynamic") == "Dynamic"
        return nil if unknown.empty?

        list = unknown.length == 1 ? unknown.first : "#{unknown[0...-1].join(", ")} and #{unknown.last}"
        "Review: the Ruby source gives no type for #{list}. Read #{method.fetch(:ruby_name)} and replace Dynamic."
      end

      def inferred_function_lines(method, access, args)
        ruby_name = method.fetch(:ruby_name)
        haxe_name = Common.haxe_method_name(ruby_name)
        return_type = method.fetch(:return_type, "Dynamic")
        lines = [
          "\t// #{method.fetch(:comment) { untyped_review_note(method) || "Inferred from Ruby source; check the types after review." }}",
        ]
        lines << "\t@:native(#{Common.haxe_string(ruby_name)})" if haxe_name != ruby_name
        lines << "\t#{access} #{haxe_name}(#{args.join(", ")}):#{return_type};"
        lines
      end

      def write_template(template_path)
        safe_template_path = checked_template_path(template_path)
        haxe_class = "#{Common.class_name_from_path(safe_template_path)}Template"
        locals_name = "#{Common.class_name_from_path(safe_template_path)}Locals"
        package = "#{@package_name}.templates"
        path = File.join(@output_dir, "src_haxe", Common.package_path(package), "#{haxe_class}.hx")
        write_owned(path, render_template(package, haxe_class, locals_name, safe_template_path), kind: "haxe_adopted_template")
      end

      def render_template(package, haxe_class, locals_name, template_path)
        lines = [
          "package #{package};",
          "",
          "import rails.action_view.Template;",
          "",
          "typedef #{locals_name} = {",
        ]
        if @locals.empty?
          lines << "\t// Add typed locals expected by #{template_path}.html.erb."
        else
          @locals.each { |local| lines << "\tvar #{local.fetch(:name)}:#{local.fetch(:type)};" }
        end
        lines += [
          "}",
          "",
          "class #{haxe_class} {",
          "\tpublic static final template:Template<#{locals_name}> = Template.existing(#{Common.haxe_string(template_path)});",
          "}",
          "",
        ]
        lines.join("\n")
      end

      def write_extension_contracts(source)
        source_path = checked_input_file(source, "--extension-source")
        raise Error, "Extension source does not exist: #{source}" unless File.file?(source_path)

        contracts = ExtensionSourceParser.new(source_path).contracts
        if @extension_modules.any?
          contracts = contracts.select { |contract| @extension_modules.include?(contract.fetch(:module_name)) }
          missing = @extension_modules - contracts.map { |contract| contract.fetch(:module_name) }
          raise Error, "Extension module(s) not found in #{source}: #{missing.join(", ")}" if missing.any?
        end
        raise Error, "No Ruby modules with adoptable methods found in #{source}" if contracts.empty?

        package = "#{@package_name}.extensions"
        source_label = relative_output_path(source_path)
        contracts.each do |contract|
          write_extension_contract(package, source_label, contract, :instance)
          write_extension_contract(package, source_label, contract, :class_methods)
        end
      end

      def relative_output_path(path)
        path.delete_prefix("#{@output_dir}/")
      end

      def checked_package_name(value)
        package = value.to_s.strip
        unless package.match?(/\A[a-z_][A-Za-z0-9_]*(?:\.[a-z_][A-Za-z0-9_]*)*\z/)
          raise Error, "--package must be a safe Haxe package path"
        end
        package
      end

      def checked_constant_path(value, label)
        constant = value.to_s.strip
        unless constant.match?(/\A[A-Z][A-Za-z0-9_]*(?:::[A-Z][A-Za-z0-9_]*)*\z/)
          raise Error, "#{label} must be a safe Ruby constant path"
        end
        constant
      end

      def checked_template_path(value)
        Common.safe_relative_path(value, label: "--template")
      end

      def checked_gem_name(value)
        name = value.to_s.strip
        unless name.match?(/\A[a-zA-Z0-9_.-]+\z/)
          raise Error, "--gem must be a safe Bundler gem name"
        end
        name
      end

      def checked_schema_model_name(value)
        model = value.to_s.strip
        # `Admin::Product`, and also the paths `admin/product` and `Admin/Product`.
        return ModelNames.new(model, root: @output_dir).ruby_class if model.match?(/\A\w+(?:(?:::|\/)\w+)+\z/)

        unless model.match?(/\A[A-Z][A-Za-z0-9_]*\z/)
          raise Error, "--models entries must be safe Haxe/Ruby model class names, such as Product or Admin::Product"
        end
        model
      end

      def checked_input_file(value, label)
        path = File.expand_path(value, @output_dir)
        unless path == @output_dir || path.start_with?("#{@output_dir}#{File::SEPARATOR}")
          raise Error, "#{label} must stay inside the generator output/app root"
        end
        path
      end

      def safe_haxe_identifier?(value)
        name = value.to_s
        name.match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/) && !Common.haxe_keywords.include?(name)
      end

      def safe_haxe_type?(value)
        type = value.to_s
        type.match?(/\A[A-Za-z_][A-Za-z0-9_.]*(?:<\s*[A-Za-z_][A-Za-z0-9_.]*(?:\s*,\s*[A-Za-z_][A-Za-z0-9_.]*)*\s*>)?\z/)
      end

      def write_extension_contract(package, source_label, contract, kind)
        methods = contract.fetch(kind)
        return if methods.empty?

        module_name = contract.fetch(:module_name)
        suffix = kind == :instance ? "Instance" : "ClassMethods"
        haxe_class = "#{Common.class_name_from_path(module_name)}#{suffix}"
        path = File.join(@output_dir, "src_haxe", Common.package_path(package), "#{haxe_class}.hx")
        write_owned(path, render_extension_contract(package, haxe_class, module_name, source_label, methods, kind), kind: "haxe_adopted_extension")
      end

      def write_owned(path, content, kind:)
        Common.write_file(path, content, force: @force, root: @output_dir, kind: kind, source: "hxruby:adopt")
      end

      def write_schema_models
        inventory = schema_inventory
        by_model = inventory.fetch(:tables).to_h { |table| [table.fetch(:model), table] }
        # `Admin::Product` names the table `admin_products`, which alone would be `AdminProduct`.
        @schema_models.grep(/::/).each do |model|
          table = inventory.fetch(:tables).find { |candidate| candidate.fetch(:name) == ModelNames.new(model, root: @output_dir).table }
          by_model[model] = table.merge(model: model) if table
        end
        missing = @schema_models.reject { |model| by_model.key?(model) }
        raise Error, "--schema --models requested model(s) not found in #{relative_output_path(schema_path)}: #{missing.join(", ")}" if missing.any?

        @schema_models.each do |model|
          table = by_model.fetch(model)
          names = ModelNames.new(model, root: @output_dir)
          path = File.join(@output_dir, names.directory("src_haxe/models"), "#{names.model}.hx")
          write_owned(path, render_schema_model(table), kind: "haxe_adopted_schema_model")
        end
      end

      # A model whose Ruby file exists and is not RailsHx output stays
      # Rails-owned: the contract is an `extern` @:railsModel class, which gives
      # typed columns, field refs, and relations and emits no Ruby. Without the
      # `extern`, the compile would try to write app/models/<name>.rb and the
      # output ownership check would refuse it. A missing or RailsHx-owned file
      # keeps the emitted form, so a table without a model class gets one.
      def rails_owned_model_file(table)
        names = ModelNames.new(table.fetch(:model), root: @output_dir)
        path = File.join(@output_dir, names.directory("app/models"), "#{names.resource}.rb")
        return nil unless File.file?(path)
        return nil if Common.owned_file?(path, @output_dir)

        relative_output_path(path)
      end

      def render_schema_model(table)
        rails_model_file = rails_owned_model_file(table)
        names = ModelNames.new(table.fetch(:model), root: @output_dir)
        lines = ["package #{names.package("models")};", ""]
        if rails_model_file
          lines += [
            "// Rails-owned model adopted from #{relative_output_path(schema_path)}.",
            "// Runtime owner: #{rails_model_file} and the database schema. Haxe owner:",
            "// this typed contract for queries, params, and templates.",
            "// `extern` means RailsHx emits no Ruby for this class. Declare a method",
            "// that the Ruby class defines as a signature without a body, and an",
            "// existing association with @:belongsTo/@:hasMany/@:hasOne.",
            "// To move the model to Haxe later, remove `extern` and",
            "// #{rails_model_file} in the same change.",
          ]
        else
          lines += [
            "// Rails-owned table adopted from #{relative_output_path(schema_path)}.",
            "// Runtime owner: Rails/database schema. Haxe owner: typed contract for",
            "// queries, params, templates, and gradual migration into RailsHx.",
          ]
        end
        lines << "@:railsModel(#{Common.haxe_string(table.fetch(:name))})"
        lines << "@:railsTimestamps" if table.fetch(:timestamps)
        lines += [
          "#{rails_model_file ? "extern " : ""}class #{names.model} extends rails.active_record.Base<#{names.model}> {",
        ]
        table.fetch(:columns).reject { |column| column.fetch(:timestamp_column) }.each_with_index do |column, index|
          lines << "" if index.positive?
          column.fetch(:review_notes).each { |note| lines << "\t// TODO: #{note}" }
          lines << "\t@:railsColumn#{schema_column_metadata(column)}"
          json = column.fetch(:json)
          json_type = json && (column.fetch(:array) ? "Array<#{json.haxe_type(names.model)}>" : json.haxe_type(names.model))
          lines << "\tpublic var #{column.fetch(:haxe_name)}:#{json ? json.field_type(json_type) : column.fetch(:haxe_type)};"
        end
        table.fetch(:review_notes).each do |note|
          lines << ""
          lines << "\t// TODO: #{note}"
        end
        lines << "}"
        table.fetch(:columns).each { |column| lines.concat(column.fetch(:json).json_typedef(names.model)) if column.fetch(:json) }
        lines << ""
        lines.join("\n")
      end

      def schema_column_metadata(column)
        options = []
        options << (column[:primary_key] ? "primaryKey: true" : "nullable: false") unless column.fetch(:nullable)
        options << "dbType: #{Common.haxe_string(column.fetch(:rails_type))}" if column.fetch(:db_type)
        options << "precision: #{column.fetch(:precision)}" unless column.fetch(:precision).nil?
        options << "scale: #{column.fetch(:scale)}" unless column.fetch(:scale).nil?
        options << "defaultValue: #{column.fetch(:default_haxe)}" if column.fetch(:default_haxe)
        options << "index: true" if column.fetch(:index)
        options << "unique: true" if column.fetch(:unique)
        return "" if options.empty?

        "({#{options.join(", ")}})"
      end

      def schema_inventory
        @schema_inventory ||= SchemaParser.new(schema_path, allow_dynamic: @allow_dynamic).inventory.tap do |inventory|
          inventory.fetch(:tables).each { |table| table[:model] = adopted_model_name(table.fetch(:name)) || namespaced_model_name(table) || table.fetch(:model) }
        end
      end

      # Earlier releases removed the last `s` of a table name: `Boxe` for `boxes`.
      # An app that has such a contract keeps it.
      def adopted_model_name(table)
        earlier = Common.camelize(table.end_with?("ies") ? "#{table[0...-3]}y" : table.delete_suffix("s"))
        earlier if ModelNames.table_of(File.join(@output_dir, "src_haxe", "models", "#{earlier}.hx")) == table
      end

      # `Admin::Product` for the table `admin_products` when the app has
      # `app/models/admin/product.rb`. A request for `AdminProduct` keeps that name.
      def namespaced_model_name(table)
        return if @schema_models.include?(table.fetch(:model))

        file = Common.file_name(table.fetch(:model))
        root = File.join(@output_dir, "app", "models")
        path = Dir.glob("*/**/*#{file.split("_").last}.rb", base: root).find { |candidate| candidate.delete_suffix(".rb").tr("/", "_") == file }
        path&.delete_suffix(".rb")&.split("/")&.map { |part| Common.camelize(part) }&.join("::")
      end

      def schema_path
        @schema_path ||= checked_input_file(@schema_from, "--schema --from")
      end

      def migration_inventory
        MigrationInventory.new(@output_dir).inventory
      end

      def write_gem_contracts
        @gems.each do |gem_name|
          if devise_gem?(gem_name)
            write_devise_contracts(gem_name)
            next
          end

          inventory = gem_inventory(gem_name)
          contracts = gem_service_contracts(inventory)
          package = "#{@package_name}.gems.#{Common.file_name(gem_name).tr("-", "_")}"
          gem_dir = File.join(@output_dir, "src_haxe", Common.package_path(package))
          write_owned(File.join(gem_dir, "GemLayer.hx"), render_gem_layer(package, inventory), kind: "haxe_adopted_gem_layer")
          write_owned(
            File.join(@output_dir, "docs", "railshx", "gems", "#{Common.file_name(gem_name)}.md"),
            render_gem_layer_doc(inventory, contracts),
            kind: "docs"
          )
          contracts.each do |contract|
            native_name = contract.fetch(:constant_name)
            next if native_name.to_s.empty?

            haxe_class = native_name.split("::").last
            write_owned(
              File.join(gem_dir, "#{haxe_class}.hx"),
              render_service(package, haxe_class, native_name, contract.merge(source_label: "Bundler gem #{gem_name}")),
              kind: "haxe_adopted_gem_contract"
            )
          end
        end
      end

      def gem_inventory(gem_name)
        spec = resolve_bundler_gem(gem_name)
        gem_root = File.realpath(File.expand_path(spec.full_gem_path))
        raise Error, "Bundler gem #{gem_name} has an unsafe or missing path." unless File.directory?(gem_root)

        ruby_files = checked_gem_ruby_files(gem_root, gem_name)
        constants = ruby_files.flat_map { |path| GemSourceInventory.new(path).constants }.uniq.sort
        {
          name: spec.name,
          version: spec.version.to_s,
          ruby_files: ruby_files,
          constants: constants,
        }
      rescue Errno::ENOENT, Errno::EACCES => error
        raise Error, "Unable to inspect Bundler gem #{gem_name} source paths safely: #{error.message}"
      end

      # Bundler is authoritative for the installed gem root, but individual
      # lib entries may still be symlinks. Canonicalize every Ruby source and
      # reject escapes so deterministic adoption never reads an unrelated file
      # merely because it was reachable through the gem's directory tree.
      def checked_gem_ruby_files(gem_root, gem_name)
        lib_root = File.join(gem_root, "lib")
        return [] unless File.directory?(lib_root)

        real_lib_root = File.realpath(lib_root)
        unless path_inside?(real_lib_root, gem_root)
          raise Error, "Bundler gem #{gem_name} lib root escapes the resolved gem path."
        end

        Dir.glob(File.join(lib_root, "**", "*.rb")).sort.map do |source_path|
          real_source = File.realpath(source_path)
          unless File.file?(real_source) && path_inside?(real_source, real_lib_root)
            raise Error, "Bundler gem #{gem_name} Ruby source escapes the resolved gem lib root: #{source_path}"
          end

          real_source
        end.uniq
      end

      def path_inside?(path, root)
        path == root || path.start_with?("#{root}#{File::SEPARATOR}")
      end

      def resolve_bundler_gem(gem_name)
        gemfile = File.join(@output_dir, "Gemfile")
        raise Error, "Cannot adopt gem #{gem_name}: Gemfile not found in #{@output_dir}." unless File.file?(gemfile)

        require "bundler"
        lockfile = File.join(@output_dir, "Gemfile.lock")
        specs = nil
        Dir.chdir(@output_dir) do
          definition = Bundler::Definition.build(gemfile, File.file?(lockfile) ? lockfile : nil, nil)
          specs = definition.specs
        end
        spec = specs.find { |candidate| candidate.name == gem_name }
        raise Error, "Gem #{gem_name} is not installed in the app bundle. Add it to Gemfile and run bundle install." unless spec

        spec
      rescue Bundler::BundlerError => error
        raise Error, "Unable to inspect Bundler gem #{gem_name}: #{error.message}"
      end

      def gem_service_contracts(inventory)
        source_label = "Bundler gem #{inventory.fetch(:name)}"
        candidates = inventory.fetch(:ruby_files).flat_map do |source_path|
          source_contracts = ServiceSourceParser.new(source_path, source_label).contracts
          yard_contracts = YardSourceParser.new(source_path, source_label).contracts
          yard_by_constant = yard_contracts.group_by { |contract| contract.fetch(:constant_name) }

          source_contracts.map do |contract|
            # Both parsers walk the same Ripper tree, so consume matching
            # reopenings in declaration order instead of collapsing repeated
            # constants through a hash key before the cross-file merge runs.
            yard_contract = yard_by_constant.fetch(contract.fetch(:constant_name), []).shift
            if yard_contract&.fetch(:yard_signature_tags, false)
              yard_contract
            else
              contract
            end
          end
        rescue Error
          # A file Ripper cannot parse contributes no guessed signatures. Other
          # parseable files in the Bundler-resolved gem remain reviewable.
          []
        end

        candidates
          .group_by { |contract| contract.fetch(:constant_name) }
          .sort_by { |constant_name, _contracts| constant_name }
          .map { |_constant_name, contracts| merge_gem_service_contracts(contracts, source_label) }
      end

      # Ruby constants may be reopened across gem files. Aggregate them once so
      # output does not depend on a later file overwriting an earlier contract.
      # If any reopening carries real YARD signature tags, the whole constant
      # becomes strict: YARD methods win and source-only methods become review
      # comments rather than leaking shape-inferred Dynamic types.
      def merge_gem_service_contracts(contracts, source_label)
        yard_contracts = contracts.select { |contract| contract.fetch(:source_kind, "ruby_source") == "yard" }
        strict_yard = yard_contracts.any?
        selected = strict_yard ? yard_contracts : contracts
        merged = {
          constant_name: contracts.first.fetch(:constant_name),
          source_label: source_label,
          constructors: merge_gem_methods(selected, :constructors, strict_yard: strict_yard),
          instance: merge_gem_methods(selected, :instance, strict_yard: strict_yard),
          class_methods: merge_gem_methods(selected, :class_methods, strict_yard: strict_yard),
        }
        return merged unless strict_yard

        merged[:source_kind] = "yard"
        source_only = contracts - yard_contracts
        %i[constructors instance class_methods].each do |kind|
          known_names = merged.fetch(kind).map { |method| method.fetch(:ruby_name) }
          source_only.each do |contract|
            contract.fetch(kind).each do |method|
              next if known_names.include?(method.fetch(:ruby_name))

              merged.fetch(kind) << {
                ruby_name: method.fetch(:ruby_name),
                skip_reason: "no deterministic YARD signature was found for this method in the reopened gem source.",
              }
              known_names << method.fetch(:ruby_name)
            end
          end
        end
        merged
      end

      def merge_gem_methods(contracts, kind, strict_yard:)
        contracts
          .flat_map { |contract| contract.fetch(kind) }
          .group_by { |method| method.fetch(:ruby_name) }
          .map do |ruby_name, methods|
            if strict_yard && methods.length > 1
              {
                ruby_name: ruby_name,
                skip_reason: "multiple YARD-documented definitions were found across gem sources; Ruby load order is not inferred.",
              }
            else
              methods.first
            end
          end
      end

      def render_gem_layer(package, inventory)
        [
          "package #{package};",
          "",
          "// RailsHx generated this app-local gem layer from deterministic Bundler metadata.",
          "// Runtime ownership stays with the Ruby gem; this class only records the",
          "// reviewed Haxe contract boundary for application code and tooling.",
          "// Strict YARD-backed externs are precise-or-omitted. Review required:",
          "// source-only externs may contain Dynamic until deterministic metadata proves a type.",
          "class GemLayer {",
          "\tpublic static inline final gemName:String = #{Common.haxe_string(inventory.fetch(:name))};",
          "\tpublic static inline final version:String = #{Common.haxe_string(inventory.fetch(:version))};",
          "\tpublic static inline final reviewRequired:Bool = true;",
          "}",
          "",
        ].join("\n")
      end

      def render_gem_layer_doc(inventory, contracts)
        contract_lines = contracts.map do |contract|
          constant_name = contract.fetch(:constant_name)
          if contract.fetch(:source_kind, "ruby_source") == "yard"
            "- `#{constant_name}`: strict deterministic YARD contract; supported signatures are precise and uncertain methods are omitted for review."
          else
            "- `#{constant_name}`: Ruby-shape skeleton; `Dynamic` placeholders remain explicit review boundaries until deterministic type metadata is available."
          end
        end
        [
          "# RailsHx Gem Layer: #{inventory.fetch(:name)}",
          "",
          "- Gem: `#{inventory.fetch(:name)}`",
          "- Version: `#{inventory.fetch(:version)}`",
          "- Metadata source: Bundler app Gemfile plus parsed Ruby source and automatically discovered YARD tags.",
          "- Runtime owner: the Ruby gem and Bundler.",
          "- Haxe owner: app-local reviewed extern/contracts under `src_haxe/#{Common.package_path(@package_name)}/gems/#{Common.file_name(inventory.fetch(:name)).tr("-", "_")}`.",
          "",
          "## Constants Found",
          "",
          *(inventory.fetch(:constants).empty? ? ["- None found."] : inventory.fetch(:constants).map { |constant| "- `#{constant}`" }),
          "",
          "## Generated Contract Sources",
          "",
          *(contract_lines.empty? ? ["- No parseable method contracts found."] : contract_lines),
          "",
          "## Review Checklist",
          "",
          "- Strict YARD contracts never synthesize broad fallback types; review omitted-method comments and add deterministic metadata before exposing those APIs.",
          "- Replace any generated `Dynamic` placeholders with precise Haxe types where the app relies on that API.",
          "- Keep runtime setup in Ruby/Rails: Gemfile, initializers, migrations, routes, and gem generators.",
          "- Run `bundle exec rake hxruby:compile`, Rails tests, route parity, and browser/runtime gates relevant to this gem.",
          "- Treat LLM-generated edits as reviewable patches; do not remove TODO/review markers without deterministic coverage.",
          "",
        ].join("\n")
      end

      def devise_gem?(gem_name)
        gem_name == "devise"
      end

      def print_devise_inventory(inventory)
        puts "[rails:adopt:devise] #{inventory.fetch(:name)} #{inventory.fetch(:version_string)}"
        inventory.fetch(:scopes).each do |scope|
          puts "  scope: #{scope.fetch(:scope)} model=#{scope.fetch(:model)} resource=#{scope.fetch(:route_resource)}"
          puts "    route authorable: #{scope.fetch(:route_authorable)}"
          puts "    route reason: #{scope.fetch(:route_authorability_reason)}" unless scope.fetch(:route_authorable)
          puts "    modules: #{scope.fetch(:modules).join(", ")}"
          puts "    schema: #{scope.fetch(:schema_status)}"
          scope.fetch(:helpers).each { |helper| puts "    helper: #{helper}" }
        end
        diagnostics = devise_diagnostics(inventory).fetch(:diagnostics)
        if diagnostics.empty?
          puts "  diagnostics: none"
        else
          diagnostics.each { |diagnostic| puts "  diagnostic: #{diagnostic.fetch(:message)}" }
        end
        puts "  next: bin/rails generate hxruby:adopt --gem devise --write contracts"
      end

      def write_devise_contracts(gem_name)
        inventory = devise_inventory(gem_name)
        base_dir = File.join(@output_dir, ".railshx", "gems", "devise")
        write_owned(File.join(base_dir, "inventory.json"), stable_json(inventory), kind: "devise_inventory")
        write_owned(File.join(base_dir, "diagnostics.json"), stable_json(devise_diagnostics(inventory)), kind: "devise_diagnostics")
        inventory.fetch(:scopes).each do |scope|
          class_name = "#{scope.fetch(:model)}Auth"
          write_owned(
            File.join(@output_dir, "src_haxe", "app", "auth", "#{class_name}.hx"),
            render_devise_auth_contract(scope),
            kind: "devise_auth_contract"
          )
          write_devise_hhx_views(scope) if @devise_hhx_views
        end
        write_owned(File.join(@output_dir, "docs", "railshx", "gems", "devise.md"), render_devise_doc(inventory), kind: "docs")
      end

      def write_devise_hhx_views(scope)
        model = scope.fetch(:model)
        view_dir = File.join(@output_dir, "src_haxe", "views", "devise", scope.fetch(:route_resource))
        write_owned(
          File.join(view_dir, "SessionsNewView.hx"),
          render_devise_sessions_new_view(scope),
          kind: "devise_hhx_view"
        )
        if scope.fetch(:modules).include?("registerable")
          write_owned(
            File.join(view_dir, "RegistrationsNewView.hx"),
            render_devise_registrations_new_view(scope),
            kind: "devise_hhx_view"
          )
        end
        if scope.fetch(:modules).include?("recoverable")
          write_owned(
            File.join(view_dir, "PasswordsNewView.hx"),
            render_devise_passwords_new_view(scope),
            kind: "devise_hhx_view"
          )
          write_owned(
            File.join(view_dir, "PasswordsEditView.hx"),
            render_devise_passwords_edit_view(scope),
            kind: "devise_hhx_view"
          )
        end
        if scope.fetch(:modules).include?("confirmable")
          write_owned(
            File.join(view_dir, "ConfirmationsNewView.hx"),
            render_devise_confirmations_new_view(scope),
            kind: "devise_hhx_view"
          )
        end
        if scope.fetch(:modules).include?("lockable")
          write_owned(
            File.join(view_dir, "UnlocksNewView.hx"),
            render_devise_unlocks_new_view(scope),
            kind: "devise_hhx_view"
          )
        end
        puts "[rails:adopt:devise] wrote HHX view skeletons for #{model}; compile Haxe to emit Rails ERB artifacts."
      end

      def devise_inventory(gem_name)
        base = gem_inventory(gem_name)
        scopes = parse_devise_routes.map do |route_scope|
          modules = parse_devise_modules(route_scope.fetch(:model))
          schema = parse_devise_schema(route_scope.fetch(:route_resource), modules)
          {
            scope: route_scope.fetch(:scope),
            route_resource: route_scope.fetch(:route_resource),
            model: route_scope.fetch(:model),
            table: route_scope.fetch(:route_resource),
            route_authorable: route_scope.fetch(:route_authorable),
            route_authorability_reason: route_scope.fetch(:route_authorability_reason),
            modules: modules,
            helpers: devise_helpers(route_scope.fetch(:scope)),
            schema_status: schema.fetch(:status),
            schema_columns: schema.fetch(:columns),
            required_columns: schema.fetch(:required_columns),
          }
        end
        {
          version: 1,
          kind: "devise_inventory",
          name: base.fetch(:name),
          version_string: base.fetch(:version),
          ruby_files: base.fetch(:ruby_files).length,
          constants: base.fetch(:constants),
          scopes: scopes,
        }
      end

      def parse_devise_routes
        routes_path = File.join(@output_dir, "config", "routes.rb")
        raise Error, "Cannot adopt Devise: config/routes.rb not found in #{@output_dir}." unless File.file?(routes_path)

        content = File.read(routes_path)
        declarations = extract_devise_route_declarations(content, routes_path)
        raise Error, "Cannot adopt Devise: no literal devise_for scopes found in config/routes.rb." if declarations.empty?

        duplicates = declarations.map { |declaration| declaration.fetch(:resource) }.tally.select { |_resource, count| count > 1 }.keys
        raise Error, "Cannot adopt Devise: ambiguous duplicate devise_for scope(s): #{duplicates.join(", ")}." if duplicates.any?

        declarations.map do |declaration|
          resource = declaration.fetch(:resource)
          scope = Inflections.singularize(resource)
          {
            scope: scope,
            route_resource: resource,
            model: Common.class_name_from_path(scope),
            route_authorable: declaration.fetch(:route_authorable),
            route_authorability_reason: declaration.fetch(:route_authorability_reason),
          }
        end
      end

      # Devise route declarations are Ruby DSL calls, so this uses Ripper tokens
      # rather than regex. The MVP deliberately authorizes only plain top-level
      # `devise_for :users` / `devise_for "users"`; richer Rails-owned route
      # shapes still generate typed auth contracts but cannot be re-emitted by
      # Haxe-owned routes until DeviseHx supports that exact semantic subset.
      def extract_devise_route_declarations(content, routes_path)
        sexp = Ripper.sexp(content)
        raise Error, "Cannot adopt Devise: #{relative_output_path(routes_path)} is not parseable Ruby." unless sexp

        declarations = []
        depth = 0
        draw_depth = nil
        ripper_tokens_by_line(content).sort.each do |_line, tokens|
          line_depth = depth
          draw_depth ||= line_depth + 1 if rails_routes_draw_line?(tokens) && token_count(tokens, :on_kw, "do").positive?

          tokens.each_with_index do |token, index|
            next unless token.fetch(:type) == :on_ident && token.fetch(:text) == "devise_for"

            parsed = parse_devise_for_tokens(tokens, index)
            next unless parsed

            reason = nil
            if draw_depth.nil?
              reason = "existing devise_for is outside Rails.application.routes.draw; keep this route Rails-owned"
            elsif line_depth != draw_depth
              reason = "existing devise_for is nested in another routes block or scope; keep this route Rails-owned"
            elsif parsed.fetch(:has_block)
              reason = "existing devise_for uses a block; keep this route Rails-owned"
            elsif parsed.fetch(:has_options)
              reason = "existing devise_for uses unsupported options; keep this route Rails-owned"
            end

            declarations << {
              resource: parsed.fetch(:resource),
              route_authorable: reason.nil?,
              route_authorability_reason: reason || "",
            }
          end

          depth += token_count(tokens, :on_kw, "do")
          depth += token_count(tokens, :on_lbrace, "{")
          depth -= token_count(tokens, :on_kw, "end")
          depth -= token_count(tokens, :on_rbrace, "}")
          depth = 0 if depth.negative?
        end
        declarations
      end

      def ripper_tokens_by_line(content)
        Ripper.lex(content).each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |((line, column), type, text, _state), by_line|
          next if %i[on_sp on_ignored_sp on_nl on_ignored_nl on_comment].include?(type)

          by_line[line] << { type: type, text: text, column: column }
        end
      end

      def rails_routes_draw_line?(tokens)
        tokens.map { |token| token.fetch(:text) }.join.include?("Rails.application.routes.draw")
      end

      def token_count(tokens, type, text)
        tokens.count { |token| token.fetch(:type) == type && token.fetch(:text) == text }
      end

      def parse_devise_for_tokens(tokens, index)
        cursor = index + 1
        cursor += 1 if tokens[cursor]&.fetch(:type) == :on_lparen
        resource, resource_end = parse_devise_resource(tokens, cursor)
        return nil unless resource

        remaining = tokens[(resource_end + 1)..] || []
        remaining = remaining.reject { |token| token.fetch(:type) == :on_rparen }
        has_block = remaining.any? do |token|
          token.fetch(:type) == :on_kw && token.fetch(:text) == "do"
        end
        has_options = remaining.any? do |token|
          next false if token.fetch(:type) == :on_kw && %w[do end].include?(token.fetch(:text))
          next false if %i[on_lbrace on_rbrace].include?(token.fetch(:type))

          true
        end
        {
          resource: resource,
          has_block: has_block,
          has_options: has_options,
        }
      end

      def parse_devise_resource(tokens, cursor)
        token = tokens[cursor]
        return [nil, cursor] unless token

        if token.fetch(:type) == :on_symbeg && token.fetch(:text) == ":"
          name = tokens[cursor + 1]
          return [nil, cursor] unless name && %i[on_ident on_const].include?(name.fetch(:type))
          return [name.fetch(:text), cursor + 1]
        end

        if token.fetch(:type) == :on_tstring_beg
          pieces = []
          index = cursor + 1
          while tokens[index] && tokens[index].fetch(:type) != :on_tstring_end
            return [nil, cursor] unless tokens[index].fetch(:type) == :on_tstring_content

            pieces << tokens[index].fetch(:text)
            index += 1
          end
          return [nil, cursor] unless tokens[index]
          return [pieces.join, index]
        end

        [nil, cursor]
      end

      def parse_devise_modules(model_name)
        model_path = File.join(@output_dir, "app", "models", "#{Common.file_name(model_name)}.rb")
        raise Error, "Devise scope #{Common.file_name(model_name)} maps to missing model file #{relative_output_path(model_path)}." unless File.file?(model_path)

        content = File.read(model_path)
        declarations = content.scan(/\bdevise\s+([^\n]+)/).flatten
        raise Error, "Devise model #{model_name} must contain a literal devise :module declaration." if declarations.empty?

        modules = declarations.flat_map { |declaration| declaration.scan(/:(#{ruby_identifier_pattern})\b/).flatten }.uniq
        raise Error, "Devise model #{model_name} did not expose any literal Devise modules." if modules.empty?

        modules
      end

      def parse_devise_schema(table_name, modules)
        schema_path = File.join(@output_dir, "db", "schema.rb")
        raise Error, "Cannot adopt Devise: db/schema.rb not found in #{@output_dir}." unless File.file?(schema_path)

        content = File.read(schema_path)
        block = content[/^\s*create_table\s+["']#{Regexp.escape(table_name)}["'][\s\S]*?^\s*end\b/m]
        raise Error, "Cannot adopt Devise: db/schema.rb does not contain table #{table_name.inspect}." unless block

        columns = block.scan(/^\s*t\.(#{ruby_identifier_pattern})\s+["'](#{ruby_identifier_pattern})["']/).map do |type, name|
          { name: name, type: type }
        end
        column_names = columns.map { |column| column.fetch(:name) }
        required_columns = devise_required_columns(modules)
        missing_columns = required_columns - column_names
        if missing_columns.any?
          raise Error, "Cannot adopt Devise: table #{table_name} is missing required column(s): #{missing_columns.join(", ")}."
        end

        {
          status: "ok",
          columns: columns.sort_by { |column| column.fetch(:name) },
          required_columns: required_columns.sort,
        }
      end

      def devise_required_columns(modules)
        modules.flat_map do |mod|
          case mod
          when "database_authenticatable"
            %w[email encrypted_password]
          when "recoverable"
            %w[reset_password_token reset_password_sent_at]
          when "rememberable"
            %w[remember_created_at]
          when "confirmable"
            %w[confirmation_token confirmed_at confirmation_sent_at]
          when "lockable"
            %w[failed_attempts unlock_token locked_at]
          when "trackable"
            %w[sign_in_count current_sign_in_at last_sign_in_at current_sign_in_ip last_sign_in_ip]
          else
            []
          end
        end.uniq
      end

      def devise_helpers(scope)
        [
          "authenticate_#{scope}!",
          "current_#{scope}",
          "#{scope}_signed_in?",
        ]
      end

      def devise_diagnostics(inventory)
        diagnostics = inventory.fetch(:scopes).filter_map do |scope|
          next if scope.fetch(:route_authorable)

          {
            level: "warning",
            code: "devise_route_not_authorable",
            scope: scope.fetch(:scope),
            message: scope.fetch(:route_authorability_reason),
          }
        end
        {
          version: 1,
          kind: "devise_diagnostics",
          gem: inventory.fetch(:name),
          status: diagnostics.empty? ? "ok" : "review",
          diagnostics: diagnostics,
        }
      end

      def stable_json(value)
        # Ruby's bundled JSON gem may change empty-array pretty formatting across
        # versions; generator-owned artifacts should remain byte-stable in CI.
        JSON.pretty_generate(value).gsub(/\[\n\s*\n\s*\]/, "[]") + "\n"
      end

      def render_devise_auth_contract(scope)
        class_name = "#{scope.fetch(:model)}Auth"
        route_authorable = scope.fetch(:route_authorable)
        route_meta = [
          "\t\tschema: 1,",
          "\t\trouteAuthorable: #{route_authorable},",
          "\t\tresource: #{Common.haxe_string(scope.fetch(:route_resource))},",
          "\t\tmappingScope: #{Common.haxe_string(scope.fetch(:scope))},",
          "\t\trubyClass: #{Common.haxe_string(scope.fetch(:model))},",
          "\t\thaxeModel: #{Common.haxe_string("models.#{scope.fetch(:model)}")}",
        ]
        unless route_authorable
          route_meta[-1] = "#{route_meta[-1]},"
          route_meta << "\t\treason: #{Common.haxe_string(scope.fetch(:route_authorability_reason))}"
        end
        [
          "package app.auth;",
          "",
          "import devisehx.Auth;",
          "import devisehx.AuthFilter;",
          "import devisehx.DeviseScope;",
          "import devisehx.RouteResource;",
          "import devisehx.ScopeName;",
          "import models.#{scope.fetch(:model)};",
          "import rails.action_controller.Base;",
          "",
          "// Generated by DeviseHx from deterministic Bundler, route, model, and schema metadata.",
          "// Runtime ownership stays with Devise/Rails; this class is an app-local typed",
          "// contract that gives Haxe completion for the concrete Devise scope helpers.",
          "@:rubyNoEmit",
          "final class #{class_name} {",
          "\t@:deviseHxRoute({",
          *route_meta,
          "\t})",
          "\tpublic static final scope:DeviseScope<#{scope.fetch(:model)}> = DeviseScope.of(ScopeName.named(#{Common.haxe_string(scope.fetch(:scope))}), RouteResource.named(#{Common.haxe_string(scope.fetch(:route_resource))}), #{scope.fetch(:model)});",
          "",
          "\t@:railsFilterMethod(#{Common.haxe_string("authenticate_#{scope.fetch(:scope)}!")})",
          "\tpublic static final authenticate:AuthFilter<#{scope.fetch(:model)}> = Auth.require(scope);",
          "",
          "\tpublic static inline function current(controller:Base):Null<#{scope.fetch(:model)}> {",
          "\t\treturn Auth.current(controller, scope);",
          "\t}",
          "",
          "\t@:railsRequiresFilter(#{Common.haxe_string("authenticate_#{scope.fetch(:scope)}!")})",
          "\tpublic static inline function currentRequired(controller:Base):#{scope.fetch(:model)} {",
          "\t\treturn Auth.currentRequired(controller, scope);",
          "\t}",
          "",
          "\tpublic static inline function signedIn(controller:Base):Bool {",
          "\t\treturn Auth.signedIn(controller, scope);",
          "\t}",
          "",
          "\tpublic static inline function signIn(controller:Base, resource:#{scope.fetch(:model)}):Void {",
          "\t\tAuth.signIn(controller, scope, resource);",
          "\t}",
          "",
          "\tpublic static inline function signOut(controller:Base):Void {",
          "\t\tAuth.signOut(controller, scope);",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_devise_sessions_new_view(scope)
        model = scope.fetch(:model)
        auth_class = "#{model}Auth"
        route_resource = scope.fetch(:route_resource)
        [
          "package views.devise.#{route_resource};",
          "",
          "import app.auth.#{auth_class};",
          "import devisehx.hhx.AuthLinks;",
          "import devisehx.hhx.DeviseFormFields;",
          "import models.#{model};",
          "import rails.action_view.FlashMessages;",
          "import rails.action_view.HtmlNode;",
          "",
          "// Generated DeviseHx HHX session view skeleton.",
          "// Devise/Rails still owns authentication runtime behavior; this Haxe file",
          "// owns the typed template source and compiles to app/views/devise/sessions/new.html.erb.",
          "// Type safety: AuthLinks.sessionPath validates #{auth_class}.scope metadata,",
          "// DeviseFormFields lowers checked Haxe refs to Devise's Rails form keys,",
          "// and FlashMessages reads ordinary Rails flash without authoring raw ERB.",
          "@:railsTemplate(\"devise/sessions/new\")",
          "class SessionsNewView {",
          "\tpublic static function render(resource:#{model}):HtmlNode {",
          "\t\treturn <main class=\"devisehx-auth-shell\">",
          "\t\t\t<section class=\"devisehx-auth-card\">",
          "\t\t\t\t<span class=\"eyebrow\">DeviseHx session</span>",
          "\t\t\t\t<h1>Sign in</h1>",
          "\t\t\t\t<p>Devise owns Warden and password verification; RailsHx owns this typed HHX source.</p>",
          "\t\t\t\t<if ${FlashMessages.hasMessage()}>",
          "\t\t\t\t\t<div class=${\"devisehx-flash is-\" + FlashMessages.kind()} role=\"alert\">",
          "\t\t\t\t\t\t${FlashMessages.message()}",
          "\t\t\t\t\t</div>",
          "\t\t\t\t</if>",
          "\t\t\t\t<form_with url=${AuthLinks.sessionPath(#{auth_class}.scope)} scope=\"#{scope.fetch(:scope)}\" local class=\"devisehx-auth-form\">",
          "\t\t\t\t\t<div>",
          "\t\t\t\t\t\t<field_label name=${DeviseFormFields.email}>Email</field_label>",
          "\t\t\t\t\t\t<email_field name=${DeviseFormFields.email} autocomplete=\"email\" required />",
          "\t\t\t\t\t</div>",
          "\t\t\t\t\t<div>",
          "\t\t\t\t\t\t<field_label name=${DeviseFormFields.password}>Password</field_label>",
          "\t\t\t\t\t\t<password_field name=${DeviseFormFields.password} autocomplete=\"current-password\" required />",
          "\t\t\t\t\t</div>",
          "\t\t\t\t\t<submit type=\"submit\">Sign in</submit>",
          "\t\t\t\t</form_with>",
          "\t\t\t\t<link_to url=${AuthLinks.signUpPath(#{auth_class}.scope)} class=\"devisehx-secondary-link\">Create an account</link_to>",
          "\t\t\t</section>",
          "\t\t</main>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_devise_registrations_new_view(scope)
        model = scope.fetch(:model)
        auth_class = "#{model}Auth"
        route_resource = scope.fetch(:route_resource)
        [
          "package views.devise.#{route_resource};",
          "",
          "import app.auth.#{auth_class};",
          "import devisehx.hhx.AuthLinks;",
          "import devisehx.hhx.DeviseErrors;",
          "import devisehx.hhx.DeviseFormFields;",
          "import models.#{model};",
          "import rails.action_view.HtmlNode;",
          "",
          "// Generated DeviseHx HHX registration view skeleton.",
          "// The compiler checks that DeviseErrors receives a DeviseResource<#{model}>",
          "// and DeviseFormFields emits Rails' expected snake_case form keys.",
          "@:railsTemplate(\"devise/registrations/new\")",
          "class RegistrationsNewView {",
          "\tpublic static function render(resource:#{model}):HtmlNode {",
          "\t\treturn <main class=\"devisehx-auth-shell\">",
          "\t\t\t<section class=\"devisehx-auth-card\">",
          "\t\t\t\t<span class=\"eyebrow\">DeviseHx registration</span>",
          "\t\t\t\t<h1>Create your account</h1>",
          "\t\t\t\t<if ${DeviseErrors.hasAny(resource)}>",
          "\t\t\t\t\t<section class=\"devisehx-errors\" aria-label=\"Registration errors\">",
          "\t\t\t\t\t\t<strong>${DeviseErrors.count(resource)}</strong>",
          "\t\t\t\t\t\t<ul>",
          "\t\t\t\t\t\t\t<for ${message in DeviseErrors.fullMessages(resource)}>",
          "\t\t\t\t\t\t\t\t<li>${message}</li>",
          "\t\t\t\t\t\t\t</for>",
          "\t\t\t\t\t\t</ul>",
          "\t\t\t\t\t</section>",
          "\t\t\t\t</if>",
          "\t\t\t\t<form_with url=${AuthLinks.registrationPath(#{auth_class}.scope)} scope=\"#{scope.fetch(:scope)}\" local class=\"devisehx-auth-form\">",
          "\t\t\t\t\t<div>",
          "\t\t\t\t\t\t<field_label name=${DeviseFormFields.email}>Email</field_label>",
          "\t\t\t\t\t\t<email_field name=${DeviseFormFields.email} autocomplete=\"email\" required />",
          "\t\t\t\t\t</div>",
          "\t\t\t\t\t<div>",
          "\t\t\t\t\t\t<field_label name=${DeviseFormFields.password}>Password</field_label>",
          "\t\t\t\t\t\t<password_field name=${DeviseFormFields.password} autocomplete=\"new-password\" required />",
          "\t\t\t\t\t</div>",
          "\t\t\t\t\t<div>",
          "\t\t\t\t\t\t<field_label name=${DeviseFormFields.passwordConfirmation}>Confirm password</field_label>",
          "\t\t\t\t\t\t<password_field name=${DeviseFormFields.passwordConfirmation} autocomplete=\"new-password\" required />",
          "\t\t\t\t\t</div>",
          "\t\t\t\t\t<submit type=\"submit\">Create account</submit>",
          "\t\t\t\t</form_with>",
          "\t\t\t\t<link_to url=${AuthLinks.signInPath(#{auth_class}.scope)} class=\"devisehx-secondary-link\">Already have an account?</link_to>",
          "\t\t\t</section>",
          "\t\t</main>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_devise_passwords_new_view(scope)
        model = scope.fetch(:model)
        auth_class = "#{model}Auth"
        route_resource = scope.fetch(:route_resource)
        [
          "package views.devise.#{route_resource};",
          "",
          "import app.auth.#{auth_class};",
          "import devisehx.hhx.AuthLinks;",
          "import devisehx.hhx.DeviseErrors;",
          "import devisehx.hhx.DeviseFormFields;",
          "import models.#{model};",
          "import rails.action_view.HtmlNode;",
          "",
          "// Generated DeviseHx HHX password reset request view skeleton.",
          "// Recoverable remains Devise-owned at runtime; this view only gives Haxe",
          "// authors typed route helpers, typed field refs, typed resource errors, and HHX source.",
          "@:railsTemplate(\"devise/passwords/new\")",
          "class PasswordsNewView {",
          "\tpublic static function render(resource:#{model}):HtmlNode {",
          "\t\treturn <main class=\"devisehx-auth-shell\">",
          "\t\t\t<section class=\"devisehx-auth-card\">",
          "\t\t\t\t<span class=\"eyebrow\">DeviseHx password reset</span>",
          "\t\t\t\t<h1>Reset your password</h1>",
          "\t\t\t\t<p>Devise sends reset instructions; RailsHx keeps the form action and errors typed.</p>",
          "\t\t\t\t<if ${DeviseErrors.hasAny(resource)}>",
          "\t\t\t\t\t<section class=\"devisehx-errors\" aria-label=\"Password reset errors\">",
          "\t\t\t\t\t\t<ul>",
          "\t\t\t\t\t\t\t<for ${message in DeviseErrors.fullMessages(resource)}>",
          "\t\t\t\t\t\t\t\t<li>${message}</li>",
          "\t\t\t\t\t\t\t</for>",
          "\t\t\t\t\t\t</ul>",
          "\t\t\t\t\t</section>",
          "\t\t\t\t</if>",
          "\t\t\t\t<form_with url=${AuthLinks.passwordPath(#{auth_class}.scope)} scope=\"#{scope.fetch(:scope)}\" local class=\"devisehx-auth-form\">",
          "\t\t\t\t\t<div>",
          "\t\t\t\t\t\t<field_label name=${DeviseFormFields.email}>Email</field_label>",
          "\t\t\t\t\t\t<email_field name=${DeviseFormFields.email} autocomplete=\"email\" required />",
          "\t\t\t\t\t</div>",
          "\t\t\t\t\t<submit type=\"submit\">Send reset instructions</submit>",
          "\t\t\t\t</form_with>",
          "\t\t\t\t<link_to url=${AuthLinks.signInPath(#{auth_class}.scope)} class=\"devisehx-secondary-link\">Back to sign in</link_to>",
          "\t\t\t</section>",
          "\t\t</main>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_devise_passwords_edit_view(scope)
        model = scope.fetch(:model)
        auth_class = "#{model}Auth"
        route_resource = scope.fetch(:route_resource)
        [
          "package views.devise.#{route_resource};",
          "",
          "import app.auth.#{auth_class};",
          "import devisehx.hhx.AuthLinks;",
          "import devisehx.hhx.DeviseErrors;",
          "import devisehx.hhx.DeviseFormFields;",
          "import models.#{model};",
          "import rails.action_view.HtmlNode;",
          "",
          "// Generated DeviseHx HHX password edit view skeleton.",
          "// The typed `resource.resetPasswordToken` value comes from the",
          "// recoverable schema column and lowers to Devise's conventional",
          "// `reset_password_token` hidden form key in the generated Rails ERB.",
          "@:railsTemplate(\"devise/passwords/edit\")",
          "class PasswordsEditView {",
          "\tpublic static function render(resource:#{model}):HtmlNode {",
          "\t\treturn <main class=\"devisehx-auth-shell\">",
          "\t\t\t<section class=\"devisehx-auth-card\">",
          "\t\t\t\t<span class=\"eyebrow\">DeviseHx password reset</span>",
          "\t\t\t\t<h1>Choose a new password</h1>",
          "\t\t\t\t<if ${DeviseErrors.hasAny(resource)}>",
          "\t\t\t\t\t<section class=\"devisehx-errors\" aria-label=\"Password update errors\">",
          "\t\t\t\t\t\t<strong>${DeviseErrors.count(resource)}</strong>",
          "\t\t\t\t\t\t<ul>",
          "\t\t\t\t\t\t\t<for ${message in DeviseErrors.fullMessages(resource)}>",
          "\t\t\t\t\t\t\t\t<li>${message}</li>",
          "\t\t\t\t\t\t\t</for>",
          "\t\t\t\t\t\t</ul>",
          "\t\t\t\t\t</section>",
          "\t\t\t\t</if>",
          "\t\t\t\t<form_with url=${AuthLinks.passwordPath(#{auth_class}.scope)} scope=\"#{scope.fetch(:scope)}\" method=\"patch\" local class=\"devisehx-auth-form\">",
          "\t\t\t\t\t<hidden_field name=${DeviseFormFields.resetPasswordToken} value=${resource.resetPasswordToken} />",
          "\t\t\t\t\t<div>",
          "\t\t\t\t\t\t<field_label name=${DeviseFormFields.password}>New password</field_label>",
          "\t\t\t\t\t\t<password_field name=${DeviseFormFields.password} autocomplete=\"new-password\" required />",
          "\t\t\t\t\t</div>",
          "\t\t\t\t\t<div>",
          "\t\t\t\t\t\t<field_label name=${DeviseFormFields.passwordConfirmation}>Confirm new password</field_label>",
          "\t\t\t\t\t\t<password_field name=${DeviseFormFields.passwordConfirmation} autocomplete=\"new-password\" required />",
          "\t\t\t\t\t</div>",
          "\t\t\t\t\t<submit type=\"submit\">Change password</submit>",
          "\t\t\t\t</form_with>",
          "\t\t\t</section>",
          "\t\t</main>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_devise_confirmations_new_view(scope)
        model = scope.fetch(:model)
        auth_class = "#{model}Auth"
        route_resource = scope.fetch(:route_resource)
        [
          "package views.devise.#{route_resource};",
          "",
          "import app.auth.#{auth_class};",
          "import devisehx.hhx.AuthLinks;",
          "import devisehx.hhx.DeviseErrors;",
          "import devisehx.hhx.DeviseFormFields;",
          "import models.#{model};",
          "import rails.action_view.HtmlNode;",
          "",
          "// Generated DeviseHx HHX confirmation request view skeleton.",
          "// Confirmable remains Devise-owned at runtime; RailsHx owns the checked",
          "// HHX source, typed Devise route helper, typed field refs, and typed resource error block.",
          "@:railsTemplate(\"devise/confirmations/new\")",
          "class ConfirmationsNewView {",
          "\tpublic static function render(resource:#{model}):HtmlNode {",
          "\t\treturn <main class=\"devisehx-auth-shell\">",
          "\t\t\t<section class=\"devisehx-auth-card\">",
          "\t\t\t\t<span class=\"eyebrow\">DeviseHx confirmation</span>",
          "\t\t\t\t<h1>Resend confirmation instructions</h1>",
          "\t\t\t\t<p>Devise owns confirmation tokens; RailsHx keeps this request form typed.</p>",
          "\t\t\t\t<if ${DeviseErrors.hasAny(resource)}>",
          "\t\t\t\t\t<section class=\"devisehx-errors\" aria-label=\"Confirmation errors\">",
          "\t\t\t\t\t\t<ul>",
          "\t\t\t\t\t\t\t<for ${message in DeviseErrors.fullMessages(resource)}>",
          "\t\t\t\t\t\t\t\t<li>${message}</li>",
          "\t\t\t\t\t\t\t</for>",
          "\t\t\t\t\t\t</ul>",
          "\t\t\t\t\t</section>",
          "\t\t\t\t</if>",
          "\t\t\t\t<form_with url=${AuthLinks.confirmationPath(#{auth_class}.scope)} scope=\"#{scope.fetch(:scope)}\" local class=\"devisehx-auth-form\">",
          "\t\t\t\t\t<div>",
          "\t\t\t\t\t\t<field_label name=${DeviseFormFields.email}>Email</field_label>",
          "\t\t\t\t\t\t<email_field name=${DeviseFormFields.email} autocomplete=\"email\" required />",
          "\t\t\t\t\t</div>",
          "\t\t\t\t\t<submit type=\"submit\">Resend confirmation</submit>",
          "\t\t\t\t</form_with>",
          "\t\t\t\t<link_to url=${AuthLinks.signInPath(#{auth_class}.scope)} class=\"devisehx-secondary-link\">Back to sign in</link_to>",
          "\t\t\t</section>",
          "\t\t</main>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_devise_unlocks_new_view(scope)
        model = scope.fetch(:model)
        auth_class = "#{model}Auth"
        route_resource = scope.fetch(:route_resource)
        [
          "package views.devise.#{route_resource};",
          "",
          "import app.auth.#{auth_class};",
          "import devisehx.hhx.AuthLinks;",
          "import devisehx.hhx.DeviseErrors;",
          "import devisehx.hhx.DeviseFormFields;",
          "import models.#{model};",
          "import rails.action_view.HtmlNode;",
          "",
          "// Generated DeviseHx HHX unlock request view skeleton.",
          "// Lockable account state stays in Devise/Rails; this checked HHX view",
          "// emits the ordinary `user_unlock_path` request form with typed field refs.",
          "@:railsTemplate(\"devise/unlocks/new\")",
          "class UnlocksNewView {",
          "\tpublic static function render(resource:#{model}):HtmlNode {",
          "\t\treturn <main class=\"devisehx-auth-shell\">",
          "\t\t\t<section class=\"devisehx-auth-card\">",
          "\t\t\t\t<span class=\"eyebrow\">DeviseHx unlock</span>",
          "\t\t\t\t<h1>Resend unlock instructions</h1>",
          "\t\t\t\t<p>Devise owns lock/unlock semantics; RailsHx keeps the route and errors typed.</p>",
          "\t\t\t\t<if ${DeviseErrors.hasAny(resource)}>",
          "\t\t\t\t\t<section class=\"devisehx-errors\" aria-label=\"Unlock errors\">",
          "\t\t\t\t\t\t<ul>",
          "\t\t\t\t\t\t\t<for ${message in DeviseErrors.fullMessages(resource)}>",
          "\t\t\t\t\t\t\t\t<li>${message}</li>",
          "\t\t\t\t\t\t\t</for>",
          "\t\t\t\t\t\t</ul>",
          "\t\t\t\t\t</section>",
          "\t\t\t\t</if>",
          "\t\t\t\t<form_with url=${AuthLinks.unlockPath(#{auth_class}.scope)} scope=\"#{scope.fetch(:scope)}\" local class=\"devisehx-auth-form\">",
          "\t\t\t\t\t<div>",
          "\t\t\t\t\t\t<field_label name=${DeviseFormFields.email}>Email</field_label>",
          "\t\t\t\t\t\t<email_field name=${DeviseFormFields.email} autocomplete=\"email\" required />",
          "\t\t\t\t\t</div>",
          "\t\t\t\t\t<submit type=\"submit\">Resend unlock instructions</submit>",
          "\t\t\t\t</form_with>",
          "\t\t\t\t<link_to url=${AuthLinks.signInPath(#{auth_class}.scope)} class=\"devisehx-secondary-link\">Back to sign in</link_to>",
          "\t\t\t</section>",
          "\t\t</main>;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def render_devise_doc(inventory)
        lines = [
          "# DeviseHx Adoption",
          "",
          "- Gem: `#{inventory.fetch(:name)}`",
          "- Version: `#{inventory.fetch(:version_string)}`",
          "- Runtime owner: Devise, Warden, Rails routes, Rails controllers, and Bundler.",
          "- Haxe owner: app-local typed auth contracts under `src_haxe/app/auth`.",
          "",
          "DeviseHx does not replace Devise. It records deterministic app metadata and emits typed Haxe contracts that call normal Rails/Devise helpers.",
          "",
          "## Scopes",
          "",
        ]
        inventory.fetch(:scopes).each do |scope|
          lines += [
            "### #{scope.fetch(:model)}",
            "",
            "- Scope: `#{scope.fetch(:scope)}`",
            "- Route resource: `#{scope.fetch(:route_resource)}`",
            "- Modules: `#{scope.fetch(:modules).join("`, `")}`",
            "- Schema status: `#{scope.fetch(:schema_status)}`",
            "- Generated contract: `app.auth.#{scope.fetch(:model)}Auth`",
            "- Typed helpers: `current`, `currentRequired`, `signedIn`, `signIn`, `signOut`, `authenticate`.",
            "",
          ]
        end
        lines += [
          "## Review Checklist",
          "",
          "- Keep Devise installation, initializer, migrations, and route macros in Rails unless a later Haxe-owned route slice explicitly takes ownership.",
          "- Run `bundle exec rake hxruby:routes` after changing Devise routes so route externs keep using Rails as the helper oracle.",
          "- Run `bundle exec rake hxruby:compile` and Rails request/browser tests after changing auth boundaries.",
          "- Treat missing/dynamic Devise metadata as a generator failure or explicit unsafe seam, not as `Dynamic` app code.",
          "",
        ]
        lines.join("\n")
      end

      def ruby_identifier_pattern
        "[A-Za-z_][A-Za-z0-9_]*"
      end

      class SchemaParser
        SAFE_RAILS_IDENTIFIER = /\A[a-z][a-z0-9_]*\z/
        # The scalar types of the shared generator mapping. The schema does not
        # know the keys of a JSON column, so its model gets a typedef to complete.
        # The types of one database follow, with the value that ActiveRecord
        # returns. A type that is not here has a value without a Haxe type, such
        # as the `IPAddr` of an `inet` column.
        COLUMN_TYPE_MAP = Field::TYPES.except("json", "jsonb", "references", "enum").merge(
          %w[uuid citext ltree macaddr enum].to_h { |type| [type, Field::Type.new(haxe: "String", db_type: true)] },
          "timestamptz" => Field::Type.new(haxe: "rails.active_support.TimeWithZone", db_type: true)
        ).freeze
        # Types of a key only, and the column type that each one makes.
        KEY_TYPES = { "primary_key" => "bigint", "bigserial" => "bigint", "serial" => "integer" }.freeze
        # Lines of a table block whose first text is SQL, not a column name:
        # `t.index "lower(email)"`, `t.check_constraint "price > 0"`.
        TABLE_RULES = %w[index check_constraint exclusion_constraint unique_constraint foreign_key].freeze

        def initialize(path, allow_dynamic:)
          @path = path
          @allow_dynamic = allow_dynamic
          raise Error, "Schema file does not exist: #{path}" unless File.file?(path)
          if File.extname(path) == ".sql"
            raise Error, "SQL/structure.sql schema adoption is not supported yet; use db/schema.rb or keep the SQL schema Rails-owned."
          end

          @source = File.read(path)
        end

        def inventory
          tables = parse_tables
          foreign_keys = parse_foreign_keys
          tables.each do |table|
            table_foreign_keys = foreign_keys.fetch(table.fetch(:name), [])
            table[:foreign_keys] = table_foreign_keys
            table_foreign_keys.each do |foreign_key|
              table[:review_notes] << "Foreign key #{foreign_key.fetch(:column)} points to #{foreign_key.fetch(:to_table)}; association inference is intentionally review-only in this adoption slice."
            end
          end
          {
            version: 1,
            source: @path,
            tables: tables,
          }
        end

        private

        def parse_tables
          @source.scan(/^\s*create_table\s+["']([^"']+)["']([^\n]*)do\s+\|t\|([\s\S]*?)^\s*end\b/m).map do |name, options, body|
            assert_safe_schema_identifier!(name, "schema table name")
            indexes = parse_indexes(body)
            columns = parse_columns(body, indexes)
            primary_key = primary_key(options)
            columns = [primary_key, *columns.reject { |column| column.fetch(:name) == primary_key.fetch(:name) }] if primary_key
            assert_unique_haxe_fields!(name, columns)
            timestamps = columns.any? { |column| column.fetch(:name) == "created_at" } &&
              columns.any? { |column| column.fetch(:name) == "updated_at" }
            {
              name: name,
              model: Common.camelize(Inflections.singularize(name)),
              columns: columns,
              indexes: indexes,
              foreign_keys: [],
              timestamps: timestamps,
              review_notes: primary_key ? [] : ["This model has no id field, because table #{name} has no primary key or one without a Haxe type."],
            }
          end
        end

        # The key that `create_table` makes, or nil for `id: false` and for a key
        # of several columns. The schema names a type only when it is not `bigint`:
        # `id: :uuid`, or `id: { type: :string, limit: 36 }`. A key without a Haxe
        # type gives nil too: it must not stop the adoption of the other tables.
        def primary_key(options)
          return nil if options.match?(/\bid:\s*false\b/) || options.match?(/\bprimary_key:\s*\[/)

          name = options[/\bprimary_key:\s*["']([^"']+)["']/, 1] || "id"
          rails_type = options[/\bid:\s*(?:\{\s*type:\s*)?:(\w+)/, 1] || "bigint"
          rails_type = KEY_TYPES.fetch(rails_type, rails_type)
          return nil unless name.match?(SAFE_RAILS_IDENTIFIER) && (@allow_dynamic || COLUMN_TYPE_MAP.key?(rails_type))

          scalar_column(name, rails_type, "null: false", []).merge(
            primary_key: true, db_type: true, review_notes: []
          )
        end

        def parse_columns(body, indexes)
          body.lines.filter_map do |line|
            match = line.match(/^\s*t[.](\w+)\s+["']([^"']+)["'](.*)$/)
            next unless match

            rails_type = match[1]
            next if TABLE_RULES.include?(rails_type)

            name = match[2]
            options = match[3]
            assert_safe_schema_identifier!(name, reference_type?(rails_type) ? "schema reference name" : "schema column name")
            if reference_type?(rails_type)
              reference_column(name, rails_type, options, indexes)
            else
              scalar_column(name, rails_type, options, indexes)
            end
          end
        end

        def scalar_column(name, rails_type, options, indexes)
          nullable = !options.match?(/\bnull:\s*false\b/)
          # `t.virtual "full_name", type: :string, as: "..."`: the database computes the value.
          computed = rails_type == "virtual"
          rails_type = options[/\btype:\s*:(\w+)/, 1] || rails_type if computed
          array = options.match?(/\barray:\s*true\b/)
          # `--allow-dynamic` keeps its result of earlier releases.
          json = Field.new(name, rails_type, required: !nullable, modifiers: []) if %w[json jsonb].include?(rails_type) && !@allow_dynamic
          type = json ? { db_type: true } : haxe_type(rails_type)
          default_haxe = default_literal(options)
          single_column_indexes = indexes.select { |index| index.fetch(:columns) == [name] }
          precision = rails_type == "decimal" ? int_option(options, "precision") : nil
          scale = rails_type == "decimal" ? int_option(options, "scale") : nil
          haxe_type = array ? "Array<#{type[:haxe]}>" : type[:haxe]
          notes = review_notes_for_column(name, rails_type, type, options)
          notes << "The database computes column #{name}. Do not assign it." if computed
          notes << "Column #{name} is an array. A RailsHx migration cannot create it; keep its migration in Rails." if array
          {
            name: name,
            haxe_name: haxe_identifier(name),
            rails_type: rails_type,
            haxe_type: nullable ? "Null<#{haxe_type}>" : haxe_type,
            json: json,
            array: array,
            nullable: nullable,
            default_haxe: default_haxe,
            db_type: type.fetch(:db_type),
            precision: precision,
            scale: scale,
            index: single_column_indexes.any?,
            unique: single_column_indexes.any? { |index| index.fetch(:unique) },
            timestamp_column: %w[created_at updated_at].include?(name),
            review_notes: notes,
          }
        end

        def reference_column(name, rails_type, options, indexes)
          column_name = name.end_with?("_id") ? name : "#{name}_id"
          nullable = !options.match?(/\bnull:\s*false\b/)
          single_column_indexes = indexes.select { |index| index.fetch(:columns) == [column_name] }
          explicit_index = bool_option(options, "index")
          {
            name: column_name,
            haxe_name: haxe_identifier(column_name),
            rails_type: "bigint",
            haxe_type: nullable ? "Null<Int>" : "Int",
            json: nil,
            array: false,
            nullable: nullable,
            default_haxe: nil,
            db_type: true,
            precision: nil,
            scale: nil,
            index: explicit_index.nil? ? single_column_indexes.any? : explicit_index,
            unique: single_column_indexes.any? { |index| index.fetch(:unique) },
            timestamp_column: false,
            review_notes: [
              "Reference #{name} from t.#{rails_type} generated #{column_name}; add a typed association after reviewing the target model.",
              ("Reference #{name} declares foreign_key: true; verify the target table before adding belongsTo metadata." if bool_option(options, "foreign_key")),
            ].compact,
          }
        end

        def parse_indexes(body)
          body.lines.filter_map do |line|
            match = line.match(/^\s*t[.]index\s+\[([^\]]+)\](.*)$/)
            next unless match

            columns = match[1].scan(/["']([^"']+)["']/).flatten
            next if columns.empty?
            columns.each { |column| assert_safe_schema_identifier!(column, "schema index column name") }

            {
              columns: columns,
              unique: match[2].match?(/\bunique:\s*true\b/),
            }
          end
        end

        def parse_foreign_keys
          @source.scan(/^\s*add_foreign_key\s+["']([^"']+)["'],\s+["']([^"']+)["'](.*)$/).each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(from, to, options), by_table|
            column = options[/\bcolumn:\s+["']([^"']+)["']/, 1] || "#{Inflections.singularize(to)}_id"
            assert_safe_schema_identifier!(from, "schema foreign-key source table")
            assert_safe_schema_identifier!(to, "schema foreign-key target table")
            assert_safe_schema_identifier!(column, "schema foreign-key column")
            by_table[from] << { column: column, to_table: to }
          end
        end

        def haxe_type(rails_type)
          mapped = COLUMN_TYPE_MAP[rails_type]
          return { haxe: mapped.haxe, db_type: mapped.db_type } if mapped
          if @allow_dynamic
            return { haxe: "Dynamic", db_type: true, dynamic: true }
          end

          raise Error, "Unsupported schema column type #{rails_type.inspect} in #{@path}; pass --allow-dynamic to generate reviewed Dynamic fields."
        end

        # The default of a column as Haxe source, or nil for a default that is no
        # text, number, or Bool. Rails writes a text as Ruby `inspect` gives it.
        def default_literal(options)
          text = options[/\bdefault:\s+("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')/, 1]
          return ruby_text(text)&.then { |value| Common.haxe_string(value) } if text

          raw = options[/\bdefault:\s+([^,]+)(?:,|\z)/, 1]&.strip
          return nil unless raw
          return nil if raw.start_with?("->")
          return raw if %w[true false].include?(raw)
          return raw if raw.match?(/\A-?[0-9]+(?:[.][0-9]+)?\z/)

          nil
        end

        # The value of a Ruby string literal. `undump` reads each escape that
        # `inspect` writes, but it accepts only ASCII.
        def ruby_text(literal)
          return literal[1..-2].gsub(/\\([\\'])/) { Regexp.last_match(1) } if literal.start_with?("'")

          literal.gsub(/[^\x00-\x7F]+/) { |characters| characters.dump[1..-2] }.undump
        rescue RuntimeError
          nil
        end

        def review_notes_for_column(name, rails_type, type, options)
          notes = []
          if type[:dynamic]
            advice = %w[json jsonb].include?(rails_type) ? "Declare a typedef with the fields of the JSON value" : "Use the Haxe type of the value that Rails returns, for example String"
            notes << "Column #{name} used unsupported type #{rails_type}; generated Dynamic because --allow-dynamic was explicit. #{advice}."
          end
          notes << "Column #{name} looks like a foreign key; add a typed association after reviewing the target model." if name.end_with?("_id")
          notes
        end

        def reference_type?(rails_type)
          rails_type == "references" || rails_type == "belongs_to"
        end

        def bool_option(options, name)
          match = options.match(/\b#{Regexp.escape(name)}:\s*(true|false)\b/)
          return nil unless match

          match[1] == "true"
        end

        def int_option(options, name)
          value = options[/\b#{Regexp.escape(name)}:\s*([0-9]+)/, 1]
          value&.to_i
        end

        def haxe_identifier(value)
          Common.haxe_identifier(Common.haxe_method_name(value))
        end

        def assert_safe_schema_identifier!(value, label)
          return if value.to_s.match?(SAFE_RAILS_IDENTIFIER)

          raise Error, "Unsupported #{label} #{value.inspect} in #{@path}; schema adoption only supports conventional lowercase Rails identifiers."
        end

        def assert_unique_haxe_fields!(table_name, columns)
          by_haxe_name = columns.group_by { |column| column.fetch(:haxe_name) }
          collision = by_haxe_name.find { |_haxe_name, entries| entries.length > 1 }
          return unless collision

          haxe_name, entries = collision
          names = entries.map { |entry| entry.fetch(:name) }.join(", ")
          raise Error, "Schema table #{table_name.inspect} maps multiple columns to Haxe field #{haxe_name}: #{names}."
        end
      end

      class GemSourceInventory
        def initialize(path)
          @path = path
          @source = File.read(path)
        end

        def constants
          sexp = Ripper.sexp(@source)
          raise Error, "Unable to parse gem source: #{@path}" unless sexp

          collect_constants(sexp)
        rescue Errno::ENOENT
          raise Error, "Gem source disappeared while reading #{@path}"
        end

        private

        def collect_constants(node, namespace = [])
          return [] unless node.is_a?(Array)

          out = []
          if node[0] == :class || node[0] == :module
            constant_name = const_name(node[1], namespace)
            out << constant_name unless constant_name.empty?
            body_node = node[0] == :class ? node[3] : node[2]
            body_statements(body_node).each do |statement|
              out.concat(collect_constants(statement, constant_name.split("::")))
            end
            return out
          end

          node.each { |child| out.concat(collect_constants(child, namespace)) if child.is_a?(Array) }
          out
        end

        def const_name(node, namespace)
          case node&.[](0)
          when :const_ref
            [*namespace, node[1][1]].join("::")
          when :const_path_ref
            [const_name(node[1], namespace), node[2][1]].reject(&:empty?).join("::")
          else
            ""
          end
        end

        def body_statements(node)
          return [] unless node&.[](0) == :bodystmt

          node[1].is_a?(Array) ? node[1].compact.reject { |item| item == :void_stmt || item&.[](0) == :void_stmt } : []
        end
      end

      def render_extension_contract(package, haxe_class, module_name, source_label, methods, kind)
        type_kind = kind == :instance ? "interface" : "class"
        lines = [
          "package #{package};",
          "",
          "// Generated by HXRuby::Generators::Adopt from #{source_label}.",
          "// Review required: Ruby source does not carry Haxe return/argument types.",
          "// Replace Dynamic placeholders with precise types as this boundary stabilizes.",
          ALLOW_UNTYPED_NOTE,
          "@:rubyMixin({module: #{Common.haxe_string(module_name)}})",
          "extern #{type_kind} #{haxe_class} {",
        ]
        methods.each do |method|
          lines.concat(render_extension_method(method, kind))
        end
        lines += [
          "}",
          "",
        ]
        lines.join("\n")
      end

      def render_extension_method(method, kind)
        if method.fetch(:complex)
          return [
            "\t// Skipped #{method.fetch(:ruby_name)}: splat, keyword, block, or post arguments need manual typing.",
          ]
        end

        ruby_name = method.fetch(:ruby_name)
        haxe_name = Common.haxe_method_name(ruby_name)
        args = method.fetch(:args).map do |arg|
          prefix = arg.fetch(:optional) ? "?" : ""
          "#{prefix}#{Common.haxe_identifier(Common.haxe_method_name(arg.fetch(:name)), fallback: "arg")}:Dynamic"
        end
        unknown = method.merge(return_type: "Dynamic", args: method.fetch(:args).map { |arg| arg.merge(type: "Dynamic") })
        access = kind == :instance ? "public function" : "public static function"
        lines = [
          "\t// #{untyped_review_note(unknown)}",
        ]
        lines << "\t@:native(#{Common.haxe_string(ruby_name)})" if haxe_name != ruby_name
        lines << "\t#{access} #{haxe_name}(#{args.join(", ")}):Dynamic;"
        lines
      end

      class ServiceSourceParser
        def initialize(path, source_label)
          @path = path
          @source_label = source_label
          @source = File.read(path)
        end

        def contracts
          sexp = Ripper.sexp(@source)
          raise Error, "Unable to parse #{parser_source_name}: #{@path}" unless sexp

          out = []
          collect_constants(sexp).each do |contract|
            next if contract.fetch(:constructors).empty? && contract.fetch(:instance).empty? && contract.fetch(:class_methods).empty?

            out << contract
          end
          out
        end

        private

        def collect_constants(node, namespace = [])
          return [] unless node.is_a?(Array)

          out = []
          if node[0] == :class || node[0] == :module
            constant_name = const_name(node[1], namespace)
            body_node = node[0] == :class ? node[3] : node[2]
            body = body_statements(body_node)
            contract = {
              constant_name: constant_name,
              source_label: @source_label,
              constructors: [],
              instance: [],
              class_methods: [],
            }.merge(contract_metadata)
            body.each do |statement|
              case statement&.[](0)
              when :def
                method = method_info(statement)
                if method.fetch(:ruby_name) == "initialize"
                  contract[:constructors] << method
                else
                  contract[:instance] << method
                end
              when :defs
                method = singleton_method_info(statement)
                contract[:class_methods] << method if method
              when :class, :module
                # `constant_name` is already fully qualified. Reusing its
                # absolute parts avoids duplicating parent namespaces at three
                # or more levels (for example Commerce::Billing::Formatter).
                out.concat(collect_constants(statement, constant_name.split("::")))
              end
            end
            out << contract
            return out
          end

          node.each { |child| out.concat(collect_constants(child, namespace)) if child.is_a?(Array) }
          out
        end

        def const_name(node, namespace)
          case node&.[](0)
          when :const_ref
            [*namespace, node[1][1]].join("::")
          when :const_path_ref
            [const_name(node[1], namespace), node[2][1]].reject(&:empty?).join("::")
          else
            ""
          end
        end

        def body_statements(node)
          return [] unless node&.[](0) == :bodystmt

          node[1].is_a?(Array) ? node[1].compact.reject { |item| item == :void_stmt || item&.[](0) == :void_stmt } : []
        end

        def method_info(node)
          {
            ruby_name: node[1][1],
            return_type: "Dynamic",
            **params_info(node[2]),
          }
        end

        def singleton_method_info(node)
          target = node[1]
          return nil unless target&.[](0) == :var_ref && target[1]&.[](1) == "self"

          {
            ruby_name: node[3][1],
            return_type: "Dynamic",
            **params_info(node[4]),
          }
        end

        def params_info(node)
          params = node
          params = node[1] if node&.[](0) == :paren
          return { args: [], complex: false } unless params&.[](0) == :params

          required = params[1] || []
          optional = params[2] || []
          rest = params[3]
          post = params[4]
          keywords = params[5]
          keyword_rest = params[6]
          block = params[7]
          args = required.map { |arg| { name: arg[1], optional: false, type: "Dynamic" } }
          args += optional.map do |arg|
            { name: arg[0][1], optional: true, type: inferred_default_type(arg[1]) }
          end
          complex = !!rest || !!post || !!keywords || !!keyword_rest || !!block
          { args: args, complex: complex }
        end

        def inferred_default_type(node)
          case node&.[](0)
          when :string_literal
            "String"
          when :var_ref
            case node[1]&.[](1)
            when "true", "false"
              "Bool"
            else
              "Dynamic"
            end
          when :@int
            "Int"
          when :@float
            "Float"
          else
            "Dynamic"
          end
        end

        # Subclasses can attach provenance while retaining the same Ripper AST
        # walk. The default parser intentionally keeps its historical source
        # shape so existing generated manifests and contracts remain stable.
        def contract_metadata
          {}
        end

        def parser_source_name
          "Ruby service source"
        end
      end

      # Parses the deterministic subset of YARD tags directly from checked Ruby
      # source. Ruby is syntax-checked with Ripper but never loaded or executed.
      # Only immediately preceding, single-line @param/@return tags participate;
      # free-form YARD types are omitted for review instead of widened to Dynamic.
      class YardSourceParser < ServiceSourceParser
        SCALAR_TYPES = {
          "String" => "String",
          "string" => "String",
          "Integer" => "Int",
          "Fixnum" => "Int",
          "integer" => "Int",
          "int" => "Int",
          "Float" => "Float",
          "float" => "Float",
          "Boolean" => "Bool",
          "bool" => "Bool",
          "TrueClass" => "Bool",
          "FalseClass" => "Bool",
          "Symbol" => "ruby.Symbol",
        }.freeze
        UNSUPPORTED_SIGNATURE_TAGS = %w[@overload @option @yield @yieldparam @yieldreturn @!method].freeze

        def initialize(path, source_label)
          super
          @source_lines = @source.lines
        end

        # Expose only the provenance bit the gem adoption lane needs. This is
        # derived from actual YARD signature tags, not from arbitrary comments,
        # so a normally documented class does not accidentally opt into the
        # strict precise-or-omitted contract.
        def contracts
          super.map do |contract|
            methods = contract.fetch(:constructors) + contract.fetch(:instance) + contract.fetch(:class_methods)
            contract.merge(yard_signature_tags: methods.any? { |method| method.fetch(:yard_signature_tags, false) })
          end
        end

        private

        def contract_metadata
          { source_kind: "yard" }
        end

        def parser_source_name
          "YARD source"
        end

        def method_info(node)
          yard_method_info(node[1][1], node[2], node[1][2][0])
        end

        def singleton_method_info(node)
          target = node[1]
          return nil unless target&.[](0) == :var_ref && target[1]&.[](1) == "self"

          yard_method_info(node[3][1], node[4], node[3][2][0])
        end

        def yard_method_info(ruby_name, params_node, line_number)
          signature = params_info(params_node)
          tags = yard_tags_for(line_number)
          if signature.fetch(:complex)
            return {
              ruby_name: ruby_name,
              **signature,
              skip_reason: "splat, keyword, block, or post arguments are outside the first deterministic YARD subset.",
              yard_signature_tags: tags.fetch(:signature_tags),
            }
          end

          unless tags.fetch(:signature_tags)
            return skipped_method(
              ruby_name,
              signature,
              "no immediately preceding YARD @param/@return tags were found.",
              yard_signature_tags: false
            )
          end
          if tags.fetch(:issues).any?
            return skipped_method(
              ruby_name,
              signature,
              tags.fetch(:issues).join(" "),
              yard_signature_tags: tags.fetch(:signature_tags)
            )
          end

          args = signature.fetch(:args)
          expected_names = args.map { |arg| arg.fetch(:name) }
          provided_names = tags.fetch(:params).keys
          missing_names = expected_names - provided_names
          extra_names = provided_names - expected_names
          if missing_names.any? || extra_names.any?
            parts = []
            parts << "missing @param tag(s) for #{missing_names.join(", ")}" if missing_names.any?
            parts << "unknown @param tag(s) for #{extra_names.join(", ")}" if extra_names.any?
            return skipped_method(
              ruby_name,
              signature,
              "YARD parameter names do not match Ruby: #{parts.join("; ")}.",
              yard_signature_tags: tags.fetch(:signature_tags)
            )
          end

          typed_args = []
          args.each do |arg|
            type_spec = tags.fetch(:params).fetch(arg.fetch(:name))
            haxe_type = yard_haxe_type(type_spec, role: :parameter)
            unless haxe_type
              return skipped_method(
                ruby_name,
                signature,
                "unsupported YARD @param #{arg.fetch(:name)} type [#{type_spec}]; use a precise scalar, nilable scalar, or Array<T> contract.",
                yard_signature_tags: tags.fetch(:signature_tags)
              )
            end
            typed_args << arg.merge(type: haxe_type)
          end

          return_type = if ruby_name == "initialize"
            "Void"
          else
            return_spec = tags[:return]
            unless return_spec
              return skipped_method(
                ruby_name,
                signature,
                "a typed @return tag is required.",
                yard_signature_tags: tags.fetch(:signature_tags)
              )
            end
            yard_haxe_type(return_spec, role: :return)
          end
          unless return_type
            return skipped_method(
              ruby_name,
              signature,
              "unsupported YARD @return type [#{tags[:return]}]; use a precise scalar, nilable scalar, Array<T>, or void contract.",
              yard_signature_tags: tags.fetch(:signature_tags)
            )
          end

          {
            ruby_name: ruby_name,
            args: typed_args,
            complex: false,
            return_type: return_type,
            comment: "Inferred from deterministic YARD @param/@return tags; verify the documented contract matches runtime behavior.",
            yard_signature_tags: tags.fetch(:signature_tags),
          }
        end

        def skipped_method(ruby_name, signature, reason, yard_signature_tags:)
          {
            ruby_name: ruby_name,
            **signature,
            skip_reason: reason,
            yard_signature_tags: yard_signature_tags,
          }
        end

        def yard_tags_for(method_line)
          lines = []
          index = method_line - 2
          while index >= 0
            # `String#lines` retains the newline. Chomp before matching so a
            # normal `# @param ...\n` line is recognized as documentation,
            # while any non-comment line still ends the attached YARD block.
            match = @source_lines[index].chomp.match(/\A\s*#\s?(.*)\z/)
            break unless match

            lines.unshift(match[1].strip)
            index -= 1
          end

          params = {}
          return_type = nil
          issues = []
          lines.each do |line|
            if (match = line.match(/\A@param\s+([A-Za-z_][A-Za-z0-9_]*)\s+\[([^\]]+)\](?:\s|\z)/))
              name = match[1]
              if params.key?(name)
                issues << "duplicate @param tag for #{name}."
              else
                params[name] = match[2].strip
              end
            elsif (match = line.match(/\A@param\s+\[([^\]]+)\]\s+([A-Za-z_][A-Za-z0-9_]*)(?:\s|\z)/))
              name = match[2]
              if params.key?(name)
                issues << "duplicate @param tag for #{name}."
              else
                params[name] = match[1].strip
              end
            elsif line.start_with?("@param")
              issues << "unsupported @param syntax #{line.inspect}; expected @param name [Type] or @param [Type] name."
            elsif (match = line.match(/\A@return\s+\[([^\]]+)\](?:\s|\z)/))
              if return_type
                issues << "multiple @return tags are outside the first deterministic YARD subset."
              else
                return_type = match[1].strip
              end
            elsif line.start_with?("@return")
              issues << "a typed @return [Type] tag is required."
            elsif UNSUPPORTED_SIGNATURE_TAGS.any? { |tag| line.start_with?(tag) }
              issues << "#{line.split.first} is outside the first deterministic YARD subset."
            end
          end

          signature_tags = lines.any? do |line|
            line.start_with?("@param", "@return", *UNSUPPORTED_SIGNATURE_TAGS)
          end
          { lines: lines, params: params, return: return_type, issues: issues, signature_tags: signature_tags }
        end

        def yard_haxe_type(raw_type, role:)
          types = split_yard_types(raw_type)
          return nil unless types && types.any?

          normalized = types.map { |type| type.strip.delete_prefix("::") }
          nilable = normalized.delete("nil")
          mapped = if normalized.sort == %w[false true]
            "Bool"
          elsif normalized.length == 1
            yard_single_haxe_type(normalized.first, role: role)
          end
          return nil unless mapped
          return mapped unless nilable
          return nil if mapped == "Void"

          "Null<#{mapped}>"
        end

        def yard_single_haxe_type(type, role:)
          return "Void" if role == :return && type == "void"
          return SCALAR_TYPES[type] if SCALAR_TYPES.key?(type)

          array_match = type.match(/\AArray\s*<(.+)>\z/)
          return nil unless array_match

          member_type = yard_haxe_type(array_match[1], role: :value)
          member_type ? "Array<#{member_type}>" : nil
        end

        def split_yard_types(raw_type)
          out = []
          token = +""
          depth = 0
          raw_type.to_s.each_char do |char|
            case char
            when "<", "(", "{"
              depth += 1
              token << char
            when ">", ")", "}"
              depth -= 1
              return nil if depth.negative?
              token << char
            when ","
              if depth.zero?
                out << token.strip
                token = +""
              else
                token << char
              end
            else
              token << char
            end
          end
          return nil unless depth.zero?

          out << token.strip
          out.reject(&:empty?)
        end
      end

      class ExtensionSourceParser
        def initialize(path)
          @path = path
          @source = File.read(path)
        end

        def contracts
          sexp = Ripper.sexp(@source)
          raise Error, "Unable to parse Ruby extension source: #{@path}" unless sexp

          out = []
          collect_modules(sexp).each do |contract|
            next if contract.fetch(:instance).empty? && contract.fetch(:class_methods).empty?

            out << contract
          end
          out
        end

        private

        def collect_modules(node, namespace = [])
          return [] unless node.is_a?(Array)

          out = []
          if node[0] == :module
            module_name = const_name(node[1], namespace)
            body = body_statements(node[2])
            contract = {
              module_name: module_name,
              instance: [],
              class_methods: [],
            }
            body.each do |statement|
              case statement&.[](0)
              when :def
                contract[:instance] << method_info(statement)
              when :defs
                method = singleton_method_info(statement)
                contract[:class_methods] << method if method
              when :module
                nested_name = const_name(statement[1], namespace + module_name.split("::"))
                if nested_name == "#{module_name}::ClassMethods"
                  body_statements(statement[2]).each do |nested_statement|
                    contract[:class_methods] << method_info(nested_statement) if nested_statement&.[](0) == :def
                  end
                else
                  out.concat(collect_modules(statement, namespace + module_name.split("::")))
                end
              end
            end
            out << contract
            return out
          end

          node.each { |child| out.concat(collect_modules(child, namespace)) if child.is_a?(Array) }
          out
        end

        def const_name(node, namespace)
          case node&.[](0)
          when :const_ref
            [*namespace, node[1][1]].join("::")
          when :const_path_ref
            [const_name(node[1], namespace), node[2][1]].reject(&:empty?).join("::")
          else
            ""
          end
        end

        def body_statements(node)
          return [] unless node&.[](0) == :bodystmt

          node[1].is_a?(Array) ? node[1].compact.reject { |item| item == :void_stmt || item&.[](0) == :void_stmt } : []
        end

        def method_info(node)
          {
            ruby_name: node[1][1],
            **params_info(node[2]),
          }
        end

        def singleton_method_info(node)
          target = node[1]
          return nil unless target&.[](0) == :var_ref && target[1]&.[](1) == "self"

          {
            ruby_name: node[3][1],
            **params_info(node[4]),
          }
        end

        def params_info(node)
          params = node
          params = node[1] if node&.[](0) == :paren
          return { args: [], complex: false } unless params&.[](0) == :params

          required = params[1] || []
          optional = params[2] || []
          rest = params[3]
          post = params[4]
          keywords = params[5]
          keyword_rest = params[6]
          block = params[7]
          args = required.map { |arg| { name: arg[1], optional: false } }
          args += optional.map { |arg| { name: arg[0][1], optional: true } }
          complex = !!rest || !!post || !!keywords || !!keyword_rest || !!block
          { args: args, complex: complex }
        end
      end
    end
  end
end
