# frozen_string_literal: true

require "digest"
require "json"
require_relative "common"
require_relative "migration_adoption_dry_run"
require_relative "migration_parser"
require_relative "migration_source_reader"
require_relative "migration_sqlite_parity"

module HXRuby
  module Generators
    class MigrationRewriteReviewError < Error; end

    # Reviews new generated Ruby for a transferred migration before
    # `-D railshx_rewrite_transferred_migration=<sha256>` accepts it.
    #
    # The define records a person's decision; it proves nothing about the
    # new Ruby. This review gives that decision static and runtime evidence:
    #
    # 1. The migration must be a transferred migration
    #    (`Common.transferred_migration_outputs`), and its file must still
    #    hold the bytes whose SHA-256 the manifest records. These recorded
    #    bytes are the history that databases may already have run.
    # 2. The current Haxe source `src_haxe/migrations/<Class>.hx` compiles in
    #    a disposable root, through the compiler of the dry-run, to the
    #    candidate Ruby at the same `db/migrate` path.
    # 3. The closed migration parser reads both files, and their normalized
    #    operations must be equal: the same calls in the same order with the
    #    same values and options. Text that the parser ignores (comments,
    #    blank lines, call parentheses, option order) can differ.
    # 4. `MigrationRewriteParity` runs both files on disposable SQLite
    #    databases when the application bundle has Rails and the sqlite3
    #    gem, and the report says so when it skips.
    #
    # The report prints the define only when the operations are equal and
    # the database comparison passed or was skipped. Every other outcome
    # raises `MigrationRewriteReviewError`, with the operation difference
    # when there is one. The review writes nothing in the application.
    class MigrationRewriteReview
      # `RailsOutputOwnership.REWRITE_TRANSFERRED_MIGRATION_DEFINE` in the compiler.
      DEFINE = "railshx_rewrite_transferred_migration"
      MANIFEST_PATH = ".railshx/manifest.json"
      # Parser diagnostics about the Prism toolchain, not about the file. They
      # keep their own message, which names the Gemfile line.
      TOOLCHAIN_DIAGNOSTICS = %w[parser_unavailable parser_version].freeze
      # Above this many line pairs, the Ruby diff shows the complete files
      # instead of the line-by-line difference.
      MAX_DIFF_CELLS = 4_000_000

      def initialize(application_root, compiler: nil, parity: nil)
        @root = File.expand_path(application_root)
        @dry_run = MigrationAdoptionDryRun.new(@root, compiler: compiler)
        @parity = parity || MigrationRewriteParity.new(@root)
      end

      # Returns the report for `relative_path` (a `db/migrate` file).
      def run(relative_path)
        relative_path = relative_path.to_s
        Common.assert_no_pending_migration_transfer!(@root)
        manifest = Common.read_manifest(@root)
        class_name = transferred_class!(manifest, relative_path)
        recorded_sha256 = manifest.fetch("outputs").find { |entry| entry["output"] == relative_path }.fetch("sha256")

        recorded_source = MigrationSourceReader.new(@root).read(relative_path)
        unless recorded_source.sha256 == recorded_sha256
          refuse!(
            "#{relative_path} has sha256 #{recorded_source.sha256}, but #{MANIFEST_PATH} records #{recorded_sha256}: " \
              "the file was edited after RailsHx recorded it, so the recorded Ruby is not on disk to compare. " \
              "Restore the file from version control and review again."
          )
        end
        recorded = parse_side(recorded_source, "recorded")
        unless recorded.class_name == class_name
          refuse!("#{relative_path} declares class #{recorded.class_name}, but #{MANIFEST_PATH} records migrations.#{class_name}.")
        end

        haxe_path = "#{Common::TRANSFER_HAXE_DIRECTORY}/#{class_name}.hx"
        haxe_source = read_haxe_source(haxe_path)
        compiled = begin
          @dry_run.compile_candidate(recorded, haxe_source)
        rescue Error => error
          refuse!("#{haxe_path} did not compile to #{relative_path} on its own in a disposable root: #{error.message}")
        end
        candidate_source = compiled.validated_source
        header = report_header(relative_path, haxe_path, haxe_source, recorded_sha256, candidate_source.sha256, recorded, compiled.haxe_version)
        ruby_diff = line_diff("recorded/#{relative_path}", "candidate/#{relative_path}", recorded_source.source, candidate_source.source)

        if candidate_source.sha256 == recorded_sha256
          return [*header, "rewrite: none. #{haxe_path} compiles to the recorded Ruby, so no define is needed."].join("\n")
        end

        candidate = parse_candidate(candidate_source, header, ruby_diff)
        recorded_operations = @dry_run.normalized_operations(recorded)
        candidate_operations = @dry_run.normalized_operations(candidate)
        unless recorded_operations == candidate_operations
          refuse!(
            [
              "The candidate Ruby for transferred migration #{relative_path} performs other operations than the recorded Ruby, " \
                "so the review prints no define.",
              *header,
              "operations: differ (recorded #{recorded_operations.length}, candidate #{candidate_operations.length})",
              line_diff("recorded operations", "candidate operations", operation_lines(recorded_operations), operation_lines(candidate_operations)),
              "--- RUBY DIFF ---",
              ruby_diff,
              keep_history_advice,
            ].join("\n")
          )
        end

        parity = run_parity(relative_path, recorded_operations, recorded_source.source, candidate_source.source, header, ruby_diff)
        [
          *header,
          "operations: equal (#{recorded_operations.length})",
          parity_line(parity),
          "--- RUBY DIFF ---",
          ruby_diff,
          "define: -D #{DEFINE}=#{candidate_source.sha256}",
          "next: compile once with that define. The compile writes the candidate Ruby above and records its digest. " \
            "Review and commit the new file, then remove the define from the build.",
        ].join("\n")
      end

      private

      # The class of a transferred migration at `relative_path`, from its two
      # manifest entries. Any other migration has no recorded history for
      # this review: an ordinary compile already rewrites a Haxe-authored
      # migration, and a Rails-owned one is not RailsHx output.
      def transferred_class!(manifest, relative_path)
        unless Common.transferred_migration_outputs(manifest).include?(relative_path)
          refuse!(
            "#{relative_path} is not a transferred migration: #{MANIFEST_PATH} has no #{Common::TRANSFER_MIGRATION_SOURCE_PREFIX}<Class> " \
              "entry for it with a #{Common::TRANSFER_HAXE_KIND} entry from #{Common::TRANSFER_HAXE_SOURCE}. " \
              "The rewrite review compares new Ruby with the history that a reviewed hxruby:adopt transfer recorded."
          )
        end
        entry = manifest.fetch("outputs").find { |output| output["output"] == relative_path }
        entry.fetch("source").delete_prefix(Common::TRANSFER_MIGRATION_SOURCE_PREFIX)
      end

      # Reads the Haxe source without following a link, inside the root and
      # under the size limit of a migration source.
      def read_haxe_source(relative)
        path = File.join(@root, relative)
        Common.assert_canonical_inside_root!(path, @root, reject_leaf_symlink: true)
        stat = File.lstat(path)
        refuse!("#{relative} must be a regular file and not a link.") unless stat.file? && !stat.symlink?

        limit = MigrationSourceReader::MAX_SOURCE_BYTES
        bytes = File.open(path, File::RDONLY | File::NOFOLLOW) { |file| file.read(limit + 1) } || +""
        refuse!("#{relative} exceeds the #{limit}-byte limit of a migration source.") if bytes.bytesize > limit

        source = bytes.force_encoding(Encoding::UTF_8)
        refuse!("#{relative} is not valid UTF-8.") unless source.valid_encoding?
        source.freeze
      rescue Errno::ENOENT
        refuse!(
          "#{relative} is missing. The review compiles the Haxe source that the transfer wrote at this path, " \
            "in package #{MigrationAdoptionDryRun::HAXE_PACKAGE}; restore it there."
        )
      rescue Errno::ELOOP
        refuse!("#{relative} must be a regular file and not a link.")
      end

      def parse_side(validated_source, side)
        MigrationParser.parse(validated_source)
      rescue MigrationParserError => error
        raise if TOOLCHAIN_DIAGNOSTICS.include?(error.diagnostic.code)

        refuse!(
          "The #{side} Ruby of #{validated_source.relative_path} is outside the closed migration grammar at " \
            "#{located(error)} The review cannot compare its operations."
        )
      end

      # The candidate side gets the Ruby diff too: a candidate outside the
      # grammar is the usual result of an operation or column type outside
      # the catalog, and the diff shows which line introduced it.
      def parse_candidate(validated_source, header, ruby_diff)
        MigrationParser.parse(validated_source)
      rescue MigrationParserError => error
        raise if TOOLCHAIN_DIAGNOSTICS.include?(error.diagnostic.code)

        refuse!(
          [
            "The candidate Ruby for transferred migration #{validated_source.relative_path} is outside the closed migration " \
              "grammar at #{located(error)} The review cannot compare its operations, so it prints no define.",
            *header,
            "operations: not comparable",
            "--- RUBY DIFF ---",
            ruby_diff,
            keep_history_advice,
          ].join("\n")
        )
      end

      def located(error)
        diagnostic = error.diagnostic
        span = diagnostic.span
        "line #{span.start_line}, column #{span.start_column} [#{diagnostic.code}]: #{diagnostic.message}"
      end

      def run_parity(relative_path, operations, recorded_ruby, candidate_ruby, header, ruby_diff)
        @parity.run(relative_path: relative_path, operations: operations, recorded_ruby: recorded_ruby, candidate_ruby: candidate_ruby)
      rescue MigrationSqliteParityError => error
        refuse!(
          [
            "The candidate Ruby for transferred migration #{relative_path} has the recorded operations, but the SQLite " \
              "database comparison failed, so the review prints no define.",
            error.message,
            *header,
            "--- RUBY DIFF ---",
            ruby_diff,
          ].join("\n")
        )
      end

      def parity_line(result)
        case result.status
        when :passed
          "parity: passed (SQLite: #{result.detail})"
        when :skipped
          "parity: skipped (#{result.detail}). The operations comparison is the only evidence; " \
            "run the migration against a disposable database before you accept it."
        else
          refuse!("The database comparison returned the unknown status #{result.status.inspect}.")
        end
      end

      def report_header(relative_path, haxe_path, haxe_source, recorded_sha256, candidate_sha256, recorded, haxe_version)
        [
          "[rails:adopt:migration:review-rewrite]",
          "migration: #{relative_path}",
          "haxe-source: #{haxe_path} sha256=#{Digest::SHA256.hexdigest(haxe_source.b)}",
          "recorded-ruby-sha256: #{recorded_sha256}",
          "candidate-ruby-sha256: #{candidate_sha256}",
          "parser: #{recorded.parser_identity} prism=#{recorded.parser_version} ruby=#{recorded.ruby_syntax_version}",
          "catalog: #{recorded.catalog_identity}",
          "compiler-profile: #{MigrationHaxeCompiler::RUBY_PROFILE}",
          "haxe-version: #{haxe_version}",
        ]
      end

      def keep_history_advice
        "Keep the recorded history: restore the Haxe source (or the compiler version) that generates the recorded Ruby, " \
          "and put the schema change in a new migration. No file changed."
      end

      def operation_lines(operations)
        operations.map { |operation| JSON.generate(operation) }
      end

      # A complete-file difference with one marker per line: ` ` for a line
      # both sides keep, `-` for a recorded line, `+` for a candidate line.
      def line_diff(left_label, right_label, left, right)
        left_lines = left.is_a?(Array) ? left : display_lines(left)
        right_lines = right.is_a?(Array) ? right : display_lines(right)
        lines = ["--- #{left_label}", "+++ #{right_label}"]
        if left_lines.length * right_lines.length > MAX_DIFF_CELLS
          left_lines.each { |line| lines << "-#{line}" }
          right_lines.each { |line| lines << "+#{line}" }
        else
          lines.concat(common_subsequence_diff(left_lines, right_lines))
        end
        lines.join("\n")
      end

      def display_lines(source)
        source.lines.map { |line| line.delete_suffix("\n").delete_suffix("\r") }
      end

      # The classic longest-common-subsequence table, walked from the start.
      def common_subsequence_diff(left, right)
        lengths = Array.new(left.length + 1) { Array.new(right.length + 1, 0) }
        (left.length - 1).downto(0) do |i|
          (right.length - 1).downto(0) do |j|
            lengths[i][j] = left[i] == right[j] ? lengths[i + 1][j + 1] + 1 : [lengths[i + 1][j], lengths[i][j + 1]].max
          end
        end
        lines = []
        i = 0
        j = 0
        while i < left.length && j < right.length
          if left[i] == right[j]
            lines << " #{left[i]}"
            i += 1
            j += 1
          elsif lengths[i + 1][j] >= lengths[i][j + 1]
            lines << "-#{left[i]}"
            i += 1
          else
            lines << "+#{right[j]}"
            j += 1
          end
        end
        left[i..].each { |line| lines << "-#{line}" }
        right[j..].each { |line| lines << "+#{line}" }
        lines
      end

      def refuse!(message)
        raise MigrationRewriteReviewError, message
      end
    end

    private_constant :MigrationRewriteReviewError
    private_constant :MigrationRewriteReview
  end
end
