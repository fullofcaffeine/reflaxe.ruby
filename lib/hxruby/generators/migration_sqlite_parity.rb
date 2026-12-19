# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "common"

module HXRuby
  module Generators
    class MigrationSqliteParityError < Error; end

    # The machinery of the SQLite migration parity comparison. Two disposable
    # Rails applications run the same `bin/rails db:*` tasks, each on its own
    # SQLite file, and the comparison reads both databases with the sqlite3
    # gem alone, not through ActiveRecord.
    #
    # Two callers share it:
    #
    # - `npm run test:migration-adoption-parity` compares adopted migrations
    #   with their Rails-owned originals (`scripts/ci/migration-adoption-sqlite-parity.rb`).
    # - The rewrite review of a transferred migration compares the recorded
    #   Ruby with a candidate rewrite (`MigrationRewriteParity`).
    #
    # The sqlite3 gem is loaded only when a database is read, so the hxruby
    # gem does not depend on it. Every Rails process runs with the
    # development environment and without any `*DATABASE_URL` variable, so a
    # disposable application cannot connect to a configured database.
    class MigrationSqliteParity
      DATABASE_PATH = "db/parity.sqlite3"
      SCHEMA_PATH = "db/schema.rb"
      # Tables that Rails owns for its own bookkeeping. Their rows hold
      # timestamps, so the comparison reads their versions and not raw rows.
      RAILS_BOOKKEEPING_TABLES = %w[ar_internal_metadata schema_migrations].freeze
      # The smallest Rails application that owns `bin/rails db:*`. It loads
      # ActiveRecord only and never calls `Bundler.require`, so no other gem
      # of the bundle is loaded.
      APPLICATION_FILES = {
        "Rakefile" => <<~RUBY,
          # frozen_string_literal: true

          require_relative "config/application"

          Rails.application.load_tasks
        RUBY
        "bin/rails" => <<~RUBY,
          #!/usr/bin/env ruby
          # Ordinary Rails command entry point for a disposable parity application.
          APP_PATH = File.expand_path("../config/application", __dir__)
          require_relative "../config/boot"
          require "rails/commands"
        RUBY
        "config/application.rb" => <<~RUBY,
          # frozen_string_literal: true

          require_relative "boot"

          require "rails"
          require "active_record/railtie"

          # Smallest Rails application that owns `bin/rails db:*` for a RailsHx
          # migration parity comparison. It loads ActiveRecord only: the
          # comparison checks database behavior, not the rest of the framework.
          module RailsHxMigrationParity
            class Application < Rails::Application
              config.load_defaults "\#{Rails::VERSION::MAJOR}.\#{Rails::VERSION::MINOR}"
              config.eager_load = false
              # The comparison reads the schema file that Rails writes after each task.
              config.active_record.dump_schema_after_migration = true
            end
          end
        RUBY
        "config/boot.rb" => <<~RUBY,
          # frozen_string_literal: true

          # The parity comparison selects the bundle. Fail instead of letting
          # Bundler search parent directories for another Gemfile.
          unless ENV["BUNDLE_GEMFILE"]
            abort "A RailsHx migration parity application needs BUNDLE_GEMFILE."
          end

          require "bundler/setup"
        RUBY
        "config/database.yml" => <<~YAML,
          # One disposable SQLite file per parity application.
          development:
            adapter: sqlite3
            database: #{DATABASE_PATH}
        YAML
        "config/environment.rb" => <<~RUBY,
          # frozen_string_literal: true

          require_relative "application"

          Rails.application.initialize!
        RUBY
      }.freeze

      RailsRun = Data.define(:success, :output)

      # Writes the disposable application into the empty directory `root`.
      def self.write_application(root)
        APPLICATION_FILES.each do |relative, content|
          path = File.join(root, relative)
          FileUtils.mkdir_p(File.dirname(path))
          File.write(path, content)
        end
        File.chmod(0o755, File.join(root, "bin/rails"))
        FileUtils.mkdir_p(File.join(root, "db", "migrate"))
      end

      # The environment of every Rails process: `overrides` (for example
      # BUNDLE_GEMFILE) over a development environment that has no migration
      # selector and no database URL.
      def self.isolated_environment(overrides = {})
        database_urls = ENV.keys.grep(/DATABASE_URL\z/).to_h { |key| [key, nil] }
        database_urls.merge("RAILS_ENV" => "development", "RACK_ENV" => nil, "VERSION" => nil, "STEP" => nil).merge(overrides)
      end

      # Which migrations Rails ran and in which direction, for example
      # "20260824000000 AddStatusToWidgets: reverted". Rails also prints the
      # call lines, which repeat the source text; two equivalent files can
      # write their options in another order, so those lines are left out.
      def self.migration_events(run)
        run.output.scan(/^== (\d{14} \w+: \w+)/).flatten
      end

      # Everything the comparison reads, without ActiveRecord. No value here
      # depends on the run: bookkeeping rows with timestamps are left out.
      def self.database_state(application)
        require "sqlite3"
        database = SQLite3::Database.new(File.join(application, DATABASE_PATH), readonly: true)
        database.results_as_hash = true
        objects = database.execute(
          "SELECT type, name, tbl_name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name"
        )
        tables = objects.select { |object| object.fetch("type") == "table" }.map { |object| object.fetch("name") }
        data_tables = tables - RAILS_BOOKKEEPING_TABLES
        {
          "sqlite_master" => objects,
          "structure" => tables.to_h { |table| [table, table_structure(database, table)] },
          "rows" => data_tables.to_h { |table| [table, database.execute("SELECT * FROM #{quote(table)} ORDER BY id")] },
          "versions" => database.execute("SELECT version FROM schema_migrations ORDER BY version").map { |row| row.fetch("version") },
          "schema_rb" => File.read(File.join(application, SCHEMA_PATH)),
        }
      ensure
        database&.close
      end

      def self.table_structure(database, table)
        indexes = database.execute("PRAGMA index_list(#{quote(table)})").map do |index|
          {
            "name" => index.fetch("name"),
            "unique" => index.fetch("unique"),
            "origin" => index.fetch("origin"),
            "partial" => index.fetch("partial"),
            "columns" => database.execute("PRAGMA index_info(#{quote(index.fetch("name"))})")
              .sort_by { |column| column.fetch("seqno") }
              .map { |column| column.fetch("name") },
          }
        end
        {
          "columns" => database.execute("PRAGMA table_info(#{quote(table)})"),
          # SQLite numbers the index list by creation order inside the current
          # table definition. Names identify the indexes, so sort by name.
          "indexes" => indexes.sort_by { |index| index.fetch("name") },
        }
      end

      def self.quote(identifier)
        %("#{identifier.gsub('"', '""')}")
      end

      attr_reader :compared_states

      # `reference` is the application whose migrations are trusted (the
      # Rails original, or the recorded Ruby); `subject` is compared with it.
      # The labels name the two sides in each failure message.
      def initialize(reference:, subject:, reference_label:, subject_label:, environment: {})
        @reference = reference
        @subject = subject
        @reference_label = reference_label
        @subject_label = subject_label
        @environment = environment
        @compared_states = 0
      end

      # Runs one `bin/rails` task in both applications and requires both to
      # succeed and to run the same migrations in the same directions.
      # Returns the run of the reference application.
      def step(label, task, variables = {})
        environment = self.class.isolated_environment(@environment.merge(variables))
        # The two applications share nothing, so their Rails processes run together.
        reference, subject = [@reference, @subject].map do |application|
          Thread.new do
            stdout, stderr, status = Open3.capture3(environment, RbConfig.ruby, "bin/rails", task, chdir: application)
            RailsRun.new(success: status.success?, output: stdout + stderr)
          end
        end.map(&:value)
        unless reference.success
          raise MigrationSqliteParityError, "#{label}: Rails failed on the #{@reference_label.upcase} migrations:\n#{reference.output}"
        end
        unless subject.success
          raise MigrationSqliteParityError, "#{label}: Rails failed on the #{@subject_label.upcase} migrations only:\n#{subject.output}"
        end
        unless self.class.migration_events(reference) == self.class.migration_events(subject)
          raise MigrationSqliteParityError, "#{label}: Rails ran different migrations or directions.\n" \
            "--- #{@reference_label}\n#{reference.output}\n--- #{@subject_label}\n#{subject.output}"
        end
        reference
      end

      # Reads both databases and requires equal states. Returns the state.
      def compare(label)
        @compared_states += 1
        reference = self.class.database_state(@reference)
        subject = self.class.database_state(@subject)
        return reference if reference == subject

        differences = reference.keys.reject { |key| reference[key] == subject[key] }.map do |key|
          "#{key}:\n--- #{@reference_label}\n#{JSON.pretty_generate(reference[key])}\n--- #{@subject_label}\n#{JSON.pretty_generate(subject[key])}"
        end
        raise MigrationSqliteParityError, "PARITY DIFFERENCE #{label}:\n#{differences.join("\n")}"
      end

      # Yields an open read-write handle of each database in turn, so a
      # caller can write the same rows into both.
      def both_databases
        require "sqlite3"
        [@reference, @subject].each do |application|
          database = SQLite3::Database.new(File.join(application, DATABASE_PATH))
          begin
            yield database
          ensure
            database.close
          end
        end
      end
    end

    # The database half of the rewrite review of a transferred migration
    # (`MigrationRewriteReview`). Two disposable applications run the same
    # synthesized baseline, then one runs the recorded Ruby and the other the
    # candidate rewrite at the same `db/migrate` path, and
    # `MigrationSqliteParity` compares them after each task: the migration,
    # rows written before and after it, a second `db:migrate`,
    # `db:migrate:redo`, `db:rollback`, and a last `db:migrate`.
    #
    # The baseline creates each table that the migration changes, with an
    # `id` and a string column for each index column that the migration does
    # not add. The comparison is differential, so the baseline only needs to
    # let both versions run; it is not the schema of the application.
    #
    # It runs only with the application bundle (BUNDLE_GEMFILE, else the
    # application Gemfile), and only when that bundle loads Rails,
    # ActiveRecord, and the sqlite3 gem. Otherwise it returns `skipped` with
    # the reason. Each Rails process runs with BUNDLE_FROZEN, so Bundler
    # cannot rewrite the application lockfile. The applications live in a
    # temporary directory; nothing in the application changes.
    class MigrationRewriteParity
      Result = Data.define(:status, :detail)
      BASELINE_NAME = "create_railshx_rewrite_review_tables"
      BASELINE_CLASS = "CreateRailshxRewriteReviewTables"
      SAFE_NAME = /\A[a-z][a-z0-9]*(?:_[a-z][a-z0-9]*)*\z/
      MIGRATION_PATH = %r{\Adb/migrate/(?<version>[0-9]{14})_[a-z][a-z0-9_]*[.]rb\z}
      PROBE = 'require "rails"; require "active_record/railtie"; require "sqlite3"; print Rails.version, " ", SQLite3::VERSION'

      def initialize(application_root, environment: ENV)
        @root = File.expand_path(application_root)
        @environment = environment
      end

      # `operations` are the normalized operations that both versions
      # perform. Returns a `Result` with status `:passed` or `:skipped`, or
      # raises `MigrationSqliteParityError` with the first difference.
      def run(relative_path:, operations:, recorded_ruby:, candidate_ruby:)
        gemfile = application_gemfile
        return skipped("no application bundle: neither BUNDLE_GEMFILE nor #{@root}/Gemfile names one") unless gemfile

        environment = { "BUNDLE_GEMFILE" => gemfile, "BUNDLE_FROZEN" => "true" }
        versions = probe(environment)
        return versions if versions.is_a?(Result)

        begin
          require "sqlite3"
        rescue LoadError => error
          return skipped("this process cannot load the sqlite3 gem (#{error.message.lines.first.to_s.strip})")
        end

        Dir.mktmpdir("hxruby-migration-rewrite-parity.") do |work|
          compared = compare(work, environment, relative_path, operations, recorded_ruby, candidate_ruby)
          Result.new(
            status: :passed,
            detail: "#{compared} compared database states with Rails #{versions.fetch(0)}, sqlite3 gem #{versions.fetch(1)}, SQLite #{SQLite3::SQLITE_VERSION}"
          )
        end
      end

      private

      def skipped(reason)
        Result.new(status: :skipped, detail: reason)
      end

      def application_gemfile
        configured = @environment["BUNDLE_GEMFILE"].to_s
        return File.expand_path(configured) if !configured.empty? && File.file?(configured)

        local = File.join(@root, "Gemfile")
        File.file?(local) ? local : nil
      end

      # Returns `[rails_version, sqlite3_version]`, or a skipped `Result` when
      # the bundle cannot load Rails, ActiveRecord, or the sqlite3 gem.
      def probe(environment)
        stdout, stderr, status = Dir.mktmpdir("hxruby-migration-rewrite-probe.") do |directory|
          Open3.capture3(MigrationSqliteParity.isolated_environment(environment), RbConfig.ruby, "-rbundler/setup", "-e", PROBE, chdir: directory)
        end
        versions = stdout.split(" ")
        return versions if status.success? && versions.length == 2

        # The first line of the error, without its `file:line:in 'method': ` prefix.
        reason = stderr.lines.map(&:strip).reject(&:empty?).first.to_s.sub(/\A\S+:\d+:in [`'][^']*': /, "")
        reason = "the probe exited with #{status.exitstatus.inspect}" if reason.empty?
        skipped("the application bundle cannot load Rails, ActiveRecord, and the sqlite3 gem (#{reason.byteslice(0, 300)})")
      end

      def compare(work, environment, relative_path, operations, recorded_ruby, candidate_ruby)
        recorded = File.join(work, "recorded")
        candidate = File.join(work, "candidate")
        match = MIGRATION_PATH.match(relative_path)
        raise MigrationSqliteParityError, "The database comparison refuses the migration path #{relative_path.inspect}." unless match

        version = match[:version]
        raise MigrationSqliteParityError, "#{relative_path} leaves no version for the baseline migration." if version.to_i.zero?

        baseline_version = format("%014d", version.to_i - 1)

        baseline = baseline_source(operations)
        { recorded => recorded_ruby, candidate => candidate_ruby }.each do |application, ruby|
          MigrationSqliteParity.write_application(application)
          File.write(File.join(application, "db", "migrate", "#{baseline_version}_#{BASELINE_NAME}.rb"), baseline)
          File.binwrite(File.join(application, relative_path), ruby)
        end

        pair = MigrationSqliteParity.new(
          reference: recorded, subject: candidate, reference_label: "recorded", subject_label: "candidate", environment: environment
        )
        row_tables = row_tables(operations)

        pair.step("baseline migration", "db:migrate", "VERSION" => baseline_version)
        insert_rows(pair, row_tables)
        before = pair.compare("after the baseline")
        expect(before.fetch("versions") == [baseline_version], "the baseline version was not recorded")

        pair.step("reviewed migration", "db:migrate")
        after = pair.compare("after the reviewed migration")
        expect(after.fetch("versions") == [baseline_version, version], "the reviewed migration was not recorded")
        expect(after.fetch("structure") != before.fetch("structure"), "the reviewed migration did not change the schema")

        insert_rows(pair, row_tables)
        migrated = pair.compare("rows after the reviewed migration")

        second = pair.step("second db:migrate", "db:migrate")
        expect(MigrationSqliteParity.migration_events(second).empty?, "a second db:migrate ran a migration again:\n#{second.output}")
        expect(pair.compare("after a second db:migrate") == migrated, "a second db:migrate changed the database")

        pair.step("redo the reviewed migration", "db:migrate:redo")
        redone = pair.compare("after db:migrate:redo")
        expect(redone.fetch("versions") == [baseline_version, version], "db:migrate:redo changed the recorded versions")
        expect(redone.fetch("structure") == migrated.fetch("structure"), "db:migrate:redo changed the schema")

        pair.step("roll back the reviewed migration", "db:rollback")
        rolled_back = pair.compare("after db:rollback")
        expect(rolled_back.fetch("versions") == [baseline_version], "db:rollback left the wrong versions")
        expect(rolled_back.fetch("structure") == before.fetch("structure"), "db:rollback did not restore the baseline schema")
        expect(rolled_back.fetch("schema_rb") == before.fetch("schema_rb"), "db:rollback did not restore db/schema.rb")

        pair.step("migrate again after the rollback", "db:migrate")
        again = pair.compare("after the repeated migration")
        expect(again.fetch("structure") == migrated.fetch("structure"), "the repeated migration built a different schema")
        pair.compared_states
      end

      # Each table the migration changes, with the columns that its indexes
      # need and that it does not add before the index. The names passed the
      # closed migration parser; they are checked again because they become
      # Ruby source here.
      def baseline_source(operations)
        tables = []
        existing = Hash.new { |hash, table| hash[table] = [] }
        added = {}
        operations.each do |operation|
          table = safe_name!(operation.fetch("table"))
          column = safe_name!(operation.fetch("column"))
          tables << table unless tables.include?(table)
          if operation.fetch("kind") == "add_column"
            added[[table, column]] = true
          elsif !added[[table, column]] && column != "id" && !existing[table].include?(column)
            existing[table] << column
          end
        end
        lines = [
          "# Synthesized by the hxruby:adopt rewrite review: each table that the reviewed",
          "# migration changes, with the columns that its indexes need.",
          "class #{BASELINE_CLASS} < ActiveRecord::Migration[7.1]",
          "  def change",
        ]
        tables.each do |table|
          lines << "    create_table :#{table} do |t|"
          existing[table].each { |column| lines << "      t.string :#{column}" }
          lines << "    end"
        end
        lines.concat(["  end", "end", ""]).join("\n")
      end

      # Tables that can take a row before and after the migration. A required
      # column without a default fails on a table with rows, and a row with
      # default values cannot fill it, so such a table gets no rows.
      def row_tables(operations)
        tables = operations.map { |operation| operation.fetch("table") }.uniq
        required = operations.select do |operation|
          operation.fetch("kind") == "add_column" && operation.fetch("nullable") == false && operation.fetch("default").nil?
        end
        tables - required.map { |operation| operation.fetch("table") }
      end

      def insert_rows(pair, tables)
        pair.both_databases do |database|
          tables.each { |table| database.execute("INSERT INTO #{MigrationSqliteParity.quote(table)} DEFAULT VALUES") }
        end
      end

      def safe_name!(name)
        return name if name.is_a?(String) && SAFE_NAME.match?(name)

        raise MigrationSqliteParityError, "The database comparison refuses the name #{name.inspect}."
      end

      def expect(condition, message)
        raise MigrationSqliteParityError, "The database comparison stopped: #{message}." unless condition
      end
    end

    private_constant :MigrationSqliteParityError
    private_constant :MigrationSqliteParity
    private_constant :MigrationRewriteParity
  end
end
