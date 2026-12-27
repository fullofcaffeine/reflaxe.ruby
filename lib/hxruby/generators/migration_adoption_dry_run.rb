# frozen_string_literal: true

require "digest"
require "fileutils"
require "open3"
require "tmpdir"
require_relative "common"
require_relative "migration_parser"
require_relative "migration_source_reader"

module HXRuby
  module Generators
    MigrationCompiledOutput = Data.define(:validated_source, :haxe_version)
    MigrationAdoptionDryRunResult = Data.define(
      :candidate_id,
      :source_path,
      :source_sha256,
      :haxe_source,
      :haxe_sha256,
      :generated_ruby_source,
      :generated_ruby_sha256,
      :haxe_version,
      :normalized_operations,
      :ruby_diff,
      :report
    )

    class MigrationAdoptionDryRunError < Error; end

    # Compiles one generated migration through the installed reflaxe.ruby target.
    # All authored and generated files stay under one disposable directory.
    class MigrationHaxeCompiler
      MAIN_CLASS = "MigrationAdoptionDryRunMain"
      # The package the migration generators and scaffold use, so the rendered
      # Haxe compiles unchanged at the src_haxe/migrations path the report names.
      HAXE_PACKAGE = "migrations"
      RUBY_PROFILE = "ruby_first"

      def initialize(application_root, haxe_command: ENV.fetch("HXRUBY_HAXE", "haxe"))
        @application_root = File.expand_path(application_root)
        @haxe_command = haxe_command
      end

      def compile(haxe_source:, main_source:, candidate:)
        haxe_version = command_output(@haxe_command, "--version", label: "Haxe version").strip
        if haxe_version.empty?
          raise Error, "Migration adoption dry-run could not identify the Haxe compiler version."
        end

        Dir.mktmpdir("hxruby-migration-adoption-compile.") do |temporary_root|
          source_root = File.join(temporary_root, "src")
          output_root = File.join(temporary_root, "ruby")
          package_root = File.join(source_root, HAXE_PACKAGE)
          FileUtils.mkdir_p(package_root)
          File.binwrite(File.join(package_root, "#{candidate.class_name}.hx"), haxe_source)
          File.binwrite(File.join(source_root, "#{MAIN_CLASS}.hx"), main_source)

          stdout, stderr, status = Open3.capture3(
            @haxe_command,
            "-D", "ruby_output=#{output_root}",
            "-D", "reflaxe_ruby_rails",
            "-D", "reflaxe_runtime",
            "-D", "reflaxe_ruby_profile=#{RUBY_PROFILE}",
            "-cp", source_root,
            "-lib", "reflaxe.ruby",
            "-main", MAIN_CLASS,
            chdir: @application_root
          )
          unless status.success?
            details = compiler_diagnostic(stdout, stderr, temporary_root)
            raise Error, "Migration adoption dry-run Haxe compile failed: #{details}"
          end

          generated_path = File.join(output_root, candidate.source_path)
          unless File.file?(generated_path) && !File.symlink?(generated_path)
            raise Error,
              "Migration adoption dry-run compiler did not emit #{candidate.source_path} in its temporary output."
          end

          validated = MigrationSourceReader.new(output_root).read(candidate.source_path)
          return MigrationCompiledOutput.new(
            validated_source: validated,
            haxe_version: haxe_version.dup.freeze
          )
        end
      rescue Errno::ENOENT => error
        raise Error,
          "Migration adoption dry-run requires an available Haxe compiler and installed reflaxe.ruby library: #{error.message}"
      end

      private

      def command_output(*command, label:)
        stdout, stderr, status = Open3.capture3(*command, chdir: @application_root)
        return stdout if status.success?

        details = compiler_diagnostic(stdout, stderr, nil)
        raise Error, "Migration adoption dry-run #{label} command failed: #{details}"
      end

      def compiler_diagnostic(stdout, stderr, temporary_root)
        details = [stdout, stderr].reject(&:empty?).join("\n").strip
        details = "compiler exited without a diagnostic" if details.empty?
        details = details.gsub(temporary_root, "<temporary-root>") if temporary_root
        details.byteslice(0, 16_384)
      end
    end

    # Owns the dry-run boundary from one admitted Rails file to verified review output.
    # It prints nothing and writes nothing in the application before all checks pass.
    class MigrationAdoptionDryRun
      HAXE_PACKAGE = MigrationHaxeCompiler::HAXE_PACKAGE
      HAXE_OUTPUT_PATH = "src_haxe/#{HAXE_PACKAGE}"
      # The first comment of the rendered Haxe. An ownership transfer writes
      # the reviewed Haxe with this one line replaced, because the line is no
      # longer true once RailsHx owns the migration.
      DRY_RUN_NOTICE = "// Dry-run candidate only. Rails owns the source migration until a later reviewed transfer."

      def initialize(application_root, compiler: nil)
        @application_root = File.expand_path(application_root)
        @compiler = compiler || MigrationHaxeCompiler.new(@application_root)
      end

      def run(relative_path)
        source = MigrationSourceReader.new(@application_root).read(relative_path)
        candidate = MigrationParser.parse(source)
        haxe_source = render_haxe(candidate)
        compiled = compile_verified(candidate, haxe_source)
        source_operations = normalized_operations(candidate)

        generated_ruby = compiled.validated_source.source
        ruby_diff = complete_file_diff(candidate.source_path, source.source, generated_ruby)
        haxe_sha256 = Digest::SHA256.hexdigest(haxe_source.b).freeze
        generated_ruby_sha256 = compiled.validated_source.sha256
        report = render_report(
          candidate,
          haxe_source,
          haxe_sha256,
          generated_ruby_sha256,
          compiled.haxe_version,
          source_operations,
          ruby_diff
        )

        MigrationAdoptionDryRunResult.new(
          candidate_id: candidate.candidate_id,
          source_path: candidate.source_path,
          source_sha256: candidate.source_sha256,
          haxe_source: haxe_source,
          haxe_sha256: haxe_sha256,
          generated_ruby_source: generated_ruby,
          generated_ruby_sha256: generated_ruby_sha256,
          haxe_version: compiled.haxe_version,
          normalized_operations: source_operations,
          ruby_diff: ruby_diff,
          report: report
        )
      end

      # Compiles `haxe_source` for `candidate` in a disposable root, reparses
      # the generated Ruby with the closed grammar, and requires the same
      # normalized operations. The dry-run passes the Haxe it renders; the
      # ownership transfer passes the Haxe it is about to write.
      def compile_verified(candidate, haxe_source)
        compiled = compile_candidate(candidate, haxe_source)
        generated_candidate = parse_generated(compiled.validated_source)
        unless normalized_operations(generated_candidate) == normalized_operations(candidate)
          raise MigrationAdoptionDryRunError,
            "Migration adoption dry-run generated Ruby operations differ from the admitted source. Review is required."
        end

        compiled
      end

      # Compiles `haxe_source` in a disposable root and returns the bounded
      # generated Ruby at `candidate.source_path`, without a round-trip check.
      # The rewrite review of a transferred migration compares the operations
      # itself, because it reports their difference instead of stopping.
      def compile_candidate(candidate, haxe_source)
        @compiler.compile(
          haxe_source: haxe_source,
          main_source: render_main(candidate),
          candidate: candidate
        )
      end

      # The order, values, and options of the admitted operations, as plain
      # frozen hashes. Two candidates perform the same catalog operations
      # exactly when these values are equal.
      def normalized_operations(candidate)
        candidate.operations.map do |operation|
          value = case operation
          when MigrationAdoptedAddColumn
            {
              "kind" => "add_column",
              "table" => operation.table,
              "column" => operation.column,
              "default" => operation.default_value,
              # `null: true` is what Rails does without the option, and the
              # compiler does not write it, so both forms are one operation.
              "nullable" => operation.nullable == false ? false : nil,
            }
          when MigrationAdoptedAddIndex
            {
              "kind" => "add_index",
              "table" => operation.table,
              "column" => operation.column,
              "name" => operation.name,
            }
          else
            raise MigrationAdoptionDryRunError,
              "Migration adoption dry-run cannot normalize the operation #{operation.class}."
          end
          value.freeze
        end.freeze
      end

      def render_haxe(candidate)
        tables = candidate.operations.map(&:table).uniq.sort
        operations = candidate.operations.map { |operation| render_haxe_operation(operation) }
        lines = [
          "package #{HAXE_PACKAGE};",
          "",
          "import rails.migration.Migration;",
          "import rails.migration.MigrationOperation;",
          "import rails.migration.MigrationOperation.*;",
          "",
          DRY_RUN_NOTICE,
          "// #{candidate.comment_omission_notice}",
          "@:railsMigration({",
          "\ttimestamp: #{Common.haxe_string(candidate.timestamp)},",
          "\tclassName: #{Common.haxe_string(candidate.class_name)},",
          "\tversion: \"7.1\",",
          "\texternalTables: [#{tables.map { |table| Common.haxe_string(table) }.join(", ")}]",
          "})",
          "class #{candidate.class_name} extends Migration {",
          "\tpublic static final operations:Array<MigrationOperation> = [",
        ]
        lines.concat(operations.map.with_index do |operation, index|
          suffix = index == operations.length - 1 ? "" : ","
          "\t\t#{operation}#{suffix}"
        end)
        lines.concat(["\t];", "}", ""])
        lines.join("\n").freeze
      end

      private

      # The generated file has the same relative path as the Rails source, so the
      # parser's own message would read as a rejection of the source. Name the
      # generated side explicitly, as the review diff does.
      def parse_generated(validated_source)
        MigrationParser.parse(validated_source)
      rescue MigrationParserError => error
        diagnostic = error.diagnostic
        span = diagnostic.span
        raise MigrationAdoptionDryRunError,
          "Migration adoption dry-run generated Ruby failed the closed migration parser at " \
            "generated/#{diagnostic.relative_path}:#{span.start_line}:#{span.start_column} " \
            "[#{diagnostic.code}]: #{diagnostic.message} The Rails source passed the same parser, " \
            "so the compiler output or the migration grammar needs a fix, not the application."
      end

      def render_haxe_operation(operation)
        case operation
        when MigrationAdoptedAddColumn
          options = []
          options << "defaultValue: #{Common.haxe_string(operation.default_value)}" unless operation.default_value.nil?
          options << "nullable: #{operation.nullable}" unless operation.nullable.nil?
          "AddColumn(#{Common.haxe_string(operation.table)}, #{Common.haxe_string(operation.column)}, " \
            "StringColumn({#{options.join(", ")}}))"
        when MigrationAdoptedAddIndex
          "AddIndex(#{Common.haxe_string(operation.table)}, #{Common.haxe_string(operation.column)}, " \
            "{name: #{Common.haxe_string(operation.name)}})"
        else
          raise MigrationAdoptionDryRunError,
            "Migration adoption dry-run cannot render the admitted operation #{operation.class}."
        end
      end

      def render_main(candidate)
        qualified = "#{HAXE_PACKAGE}.#{candidate.class_name}"
        [
          "import #{qualified};",
          "",
          "class #{MigrationHaxeCompiler::MAIN_CLASS} {",
          "\tstatic function main():Void {",
          "\t\t// Typed reference only: a migration compiles to a db/migrate file",
          "\t\t// and has no Ruby constant.",
          "\t\tvar migration:Class<#{candidate.class_name}> = null;",
          "\t}",
          "}",
          "",
        ].join("\n")
      end

      def complete_file_diff(relative_path, original, generated)
        original_lines = display_lines(original)
        generated_lines = display_lines(generated)
        lines = [
          "--- original/#{relative_path}",
          "+++ generated/#{relative_path}",
          "@@ -1,#{original_lines.length} +1,#{generated_lines.length} @@",
        ]
        original_lines.each { |line| lines << "-#{line}" }
        generated_lines.each { |line| lines << "+#{line}" }
        lines.join("\n").freeze
      end

      # Normalize only line endings for the review display. Source and generated
      # digests still bind the exact bytes, including their original line endings.
      def display_lines(source)
        source.lines.map { |line| line.delete_suffix("\n").delete_suffix("\r") }
      end

      def render_report(candidate, haxe_source, haxe_sha256, ruby_sha256, haxe_version, operations, ruby_diff)
        haxe_path = "#{HAXE_OUTPUT_PATH}/#{candidate.class_name}.hx"
        [
          "[rails:adopt:migration:dry-run]",
          "source: #{candidate.source_path}",
          "candidate: #{candidate.candidate_id}",
          "source-sha256: #{candidate.source_sha256}",
          "parser: #{candidate.parser_identity} prism=#{candidate.parser_version} ruby=#{candidate.ruby_syntax_version}",
          "catalog: #{candidate.catalog_identity}",
          "source-profile: #{candidate.compatibility_profile}",
          "compiler-profile: #{MigrationHaxeCompiler::RUBY_PROFILE}",
          "haxe-version: #{haxe_version}",
          "haxe-sha256: #{haxe_sha256}",
          "generated-ruby-sha256: #{ruby_sha256}",
          "comments: #{candidate.comment_count}",
          "omission: #{candidate.comment_omission_notice}",
          "round-trip: exact normalized operations (#{operations.length})",
          "--- HAXE ---",
          "# #{haxe_path}",
          haxe_source.chomp,
          "--- RUBY DIFF ---",
          ruby_diff,
        ].join("\n").freeze
      end
    end

    private_constant :MigrationCompiledOutput
    private_constant :MigrationAdoptionDryRunResult
    private_constant :MigrationAdoptionDryRunError
    private_constant :MigrationHaxeCompiler
    private_constant :MigrationAdoptionDryRun
  end
end
