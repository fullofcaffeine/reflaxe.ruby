# frozen_string_literal: true

# Runs the migration scenario table on one database.
#
# For each scenario, a hand-written Rails migration and the Ruby that RailsHx
# generates from Haxe start from the same baseline and run the same steps:
# migrate, migrate again, insert a row, roll back, migrate. After each step the
# script reads the schema that Rails dumps, the catalog of the database without
# ActiveRecord's schema readers, the rows, and the recorded versions. Both
# files must give equal states and errors, and the result must be the one that
# test/fixtures/migration_database_parity/scenarios.rb expects.
#
# The scenarios run through ActiveRecord::MigrationContext, which is what
# `bin/rails db:migrate` calls. The commands themselves are proven on SQLite by
# scripts/ci/migration-adoption-sqlite-parity.rb.
#
# Run it through scripts/ci/migration-database-parity.js. Usage:
#   migration-database-parity.rb prepare WORK GENERATED_MIGRATIONS
#   migration-database-parity.rb sqlite|postgresql|mysql WORK
# The PostgreSQL and MySQL servers come from HXRUBY_PARITY_POSTGRESQL_URL and
# HXRUBY_PARITY_MYSQL_URL. The script creates and drops one database there,
# with the fixed name in DATABASE, and uses no other database for its work.

require "active_record"
require "fileutils"
require "json"
require "open3"
require "stringio"

ActiveRecord::Base # loads the database configuration classes

REPOSITORY_ROOT = File.expand_path("../..", __dir__)

module MigrationDatabaseParity
  FIXTURES = File.join(REPOSITORY_ROOT, "test/fixtures/migration_database_parity")
  require File.join(FIXTURES, "scenarios")

  # The migrations that the adoption gate proves on SQLite, with their baseline.
  ADOPTION_FIXTURES = File.join(REPOSITORY_ROOT, "test/fixtures/migration_adoption_sqlite_parity/migrations")
  ADOPTED = "AdoptedMigrations"
  DATABASE = "hxruby_migration_parity"
  BASELINE_VERSION = 20_260_901_000_000

  class Failure < StandardError; end

  # Writes one directory of Rails files and one of generated files per scenario.
  class Preparation
    def initialize(work, generated)
      @work = work
      @generated = generated
    end

    def run
      names = MigrationDatabaseScenarios::ALL.map(&:name)
      generated = Dir.children(@generated).to_h { |file| [file.delete_suffix(".rb").sub(/\A\d+_/, "").camelize, file] }
      unless names.sort == generated.keys.sort
        raise Failure, "scenarios.rb and Scenarios.hx differ: #{(names - generated.keys) + (generated.keys - names)}"
      end

      MigrationDatabaseScenarios::ALL.each do |scenario|
        file = generated.fetch(scenario.name)
        write(scenario.name, "rails", file, rails_source(scenario))
        write(scenario.name, "haxe", file, File.read(File.join(@generated, file)))
        %w[rails haxe].each do |side|
          write(scenario.name, side, "#{BASELINE_VERSION}_create_parity_tables.rb", File.read(File.join(FIXTURES, "baseline.rb")))
        end
      end
      prepare_adopted_migrations
    end

    private

    def rails_source(scenario)
      transaction = scenario.ddl_transaction ? "" : "  disable_ddl_transaction!\n"
      "class #{scenario.name} < ActiveRecord::Migration[7.1]\n#{transaction}  def change\n#{scenario.rails}\n  end\nend\n"
    end

    # The adoption dry-run translates each original to Haxe and compiles it.
    # The adoption gate proves that an ordinary compile writes these bytes too.
    def prepare_adopted_migrations
      require File.join(REPOSITORY_ROOT, "lib/hxruby/generators/migration_adoption_dry_run")
      application = File.join(@work, "adoption")
      originals = Dir.children(File.join(ADOPTION_FIXTURES, "adopted")).sort
      FileUtils.mkdir_p(File.join(application, "db/migrate"))
      originals.each { |file| FileUtils.cp(File.join(ADOPTION_FIXTURES, "adopted", file), File.join(application, "db/migrate")) }
      command!(%w[haxelib newrepo], application)
      command!(["haxelib", "dev", "reflaxe.ruby", REPOSITORY_ROOT], application)

      dry_run = HXRuby::Generators.const_get(:MigrationAdoptionDryRun, false).new(application)
      baseline = Dir.children(File.join(ADOPTION_FIXTURES, "baseline")).fetch(0)
      originals.each do |file|
        write(ADOPTED, "rails", file, File.read(File.join(ADOPTION_FIXTURES, "adopted", file)))
        write(ADOPTED, "haxe", file, dry_run.run("db/migrate/#{file}").generated_ruby_source)
      end
      %w[rails haxe].each { |side| write(ADOPTED, side, baseline, File.read(File.join(ADOPTION_FIXTURES, "baseline", baseline))) }
    end

    def write(scenario, side, file, content)
      directory = File.join(@work, "scenarios", scenario, side)
      FileUtils.mkdir_p(directory)
      File.write(File.join(directory, file), content)
    end

    def command!(command, directory)
      output, status = Open3.capture2e(*command, chdir: directory)
      raise Failure, "#{command.join(" ")} failed:\n#{output}" unless status.success?
    end
  end

  # One database: how to connect, empty it, and read its catalog.
  class Database
    def self.open(name, work)
      { "sqlite" => Sqlite, "postgresql" => Postgresql, "mysql" => Mysql }.fetch(name).new(work)
    end

    # Name and version for the report, from the server itself.
    def description = "#{label} #{connection.select_value(version_query)}"

    # True when a failed migration leaves no trace.
    def ddl_transactions? = connection.supports_ddl_transactions?

    def connection = ActiveRecord::Base.lease_connection

    private

    def connect(config) = ActiveRecord::Base.establish_connection(config)

    def server_config(variable)
      url = ENV.fetch(variable) { raise Failure, "#{variable} is not set" }
      ActiveRecord::DatabaseConfigurations::ConnectionUrlResolver.new(url).to_hash
    end
  end

  class Sqlite < Database
    def initialize(work)
      super()
      @path = File.join(work, "parity.sqlite3")
    end

    def reset
      ActiveRecord::Base.connection_handler.clear_all_connections!
      FileUtils.rm_f(["", "-wal", "-shm"].map { |suffix| "#{@path}#{suffix}" })
      connect(adapter: "sqlite3", database: @path)
    end

    def label = "SQLite"

    def version_query = "SELECT sqlite_version()"

    def catalog
      connection.select_rows("SELECT type, name, tbl_name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name")
    end

    def close = nil
  end

  class Postgresql < Database
    CATALOG_QUERIES = [
      <<~SQL,
        SELECT c.relname, a.attname, a.attnum, format_type(a.atttypid, a.atttypmod), a.attnotnull,
          pg_get_expr(d.adbin, d.adrelid), col_description(c.oid, a.attnum), obj_description(c.oid)
        FROM pg_attribute a
        JOIN pg_class c ON c.oid = a.attrelid
        LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
        WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'r' AND a.attnum > 0 AND NOT a.attisdropped
        ORDER BY 1, 3
      SQL
      <<~SQL,
        SELECT pg_get_indexdef(i.indexrelid), i.indisvalid, obj_description(i.indexrelid)
        FROM pg_index i JOIN pg_class c ON c.oid = i.indexrelid
        WHERE c.relnamespace = 'public'::regnamespace ORDER BY 1
      SQL
      <<~SQL,
        SELECT conrelid::regclass::text, conname, pg_get_constraintdef(oid), convalidated
        FROM pg_constraint WHERE connamespace = 'public'::regnamespace ORDER BY 1, 2
      SQL
      "SELECT t.typname, e.enumlabel FROM pg_enum e JOIN pg_type t ON t.oid = e.enumtypid ORDER BY t.typname, e.enumsortorder",
      "SELECT nspname FROM pg_namespace WHERE nspname !~ '^pg_' ORDER BY 1",
      "SELECT extname FROM pg_extension ORDER BY 1",
    ].freeze

    def initialize(_work)
      super()
      @config = server_config("HXRUBY_PARITY_POSTGRESQL_URL")
      connect(@config)
      connection.execute("DROP DATABASE IF EXISTS #{DATABASE} WITH (FORCE)")
      connection.execute("CREATE DATABASE #{DATABASE}")
      connect(@config.merge(database: DATABASE))
      @empty = catalog
    end

    # Drops everything that a scenario can create. A new database for each
    # scenario costs a disk checkpoint, so the check proves the empty catalog.
    def reset
      connect(@config.merge(database: DATABASE))
      (connection.select_values("SELECT extname FROM pg_extension") - ["plpgsql"]).each do |extension|
        connection.execute("DROP EXTENSION #{connection.quote_column_name(extension)} CASCADE")
      end
      connection.select_values("SELECT nspname FROM pg_namespace WHERE nspname !~ '^pg_' AND nspname <> 'information_schema'").each do |schema|
        connection.execute("DROP SCHEMA #{connection.quote_column_name(schema)} CASCADE")
      end
      connection.execute("CREATE SCHEMA public")
      connect(@config.merge(database: DATABASE))
      raise Failure, "the PostgreSQL database is not empty after a reset" unless catalog == @empty
    end

    def label = "PostgreSQL"

    def version_query = "SHOW server_version"

    def catalog = CATALOG_QUERIES.map { |query| connection.select_rows(query) }

    def close
      connect(@config)
      connection.execute("DROP DATABASE IF EXISTS #{DATABASE} WITH (FORCE)")
    end
  end

  class Mysql < Database
    def initialize(_work)
      super()
      require "trilogy"
      # MySQL 8 sends the password only over TLS. The test server signs its own
      # certificate, so the client does not verify it.
      @config = server_config("HXRUBY_PARITY_MYSQL_URL").merge(ssl: true, ssl_mode: Trilogy::SSL_REQUIRED_NOVERIFY)
    end

    def reset
      connect(@config)
      connection.execute("DROP DATABASE IF EXISTS #{DATABASE}")
      connection.execute("CREATE DATABASE #{DATABASE}")
      connect(@config.merge(database: DATABASE))
    end

    def label = "MySQL"

    def version_query = "SELECT VERSION()"

    def catalog
      connection.select_values("SHOW TABLES").sort.map { |table| connection.select_rows("SHOW CREATE TABLE #{connection.quote_table_name(table)}") }
    end

    def close
      connect(@config)
      connection.execute("DROP DATABASE IF EXISTS #{DATABASE}")
    end
  end

  # One observed step: the error, if Rails stopped, and the state afterwards.
  Step = Data.define(:label, :error, :state)
  # The parts of an error that do not change between runs or Ruby versions.
  StoppedBy = Data.define(:name, :text)

  class Runner
    DATA_TABLES = %w[accounts gadgets parts widgets].freeze

    def initialize(name, work)
      @name = name
      @scenarios = File.join(work, "scenarios")
      @database = Database.open(name, work)
      @failures = []
    end

    def run
      ActiveRecord::Migration.verbose = false
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      @database.reset
      description = @database.description
      counts = MigrationDatabaseScenarios::ALL.map { |scenario| check(scenario.name, scenario.expected.fetch(@name)) }.tally
      check(ADOPTED, MigrationDatabaseScenarios::CHANGES)
      @database.close
      raise Failure, "#{@failures.length} problem(s) on #{description}:\n\n#{@failures.join("\n\n")}" if @failures.any?

      seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      puts "[migration-databases] OK #{description}, activerecord #{ActiveRecord.version}: #{counts.values.sum} scenarios " \
        "(#{counts.map { |kind, count| "#{count} #{kind}" }.join(", ")}) and the adopted migrations, in #{seconds.round} s"
    end

    private

    def check(name, expected)
      rails, haxe = %w[rails haxe].map { |side| observe(File.join(@scenarios, name, side)) }
      problems = [difference(rails, haxe, expected), unexpected(rails, expected)].compact
      problems.each { |problem| @failures << "#{name}: #{problem}" }
      expected.kind
    rescue Failure, ActiveRecord::ActiveRecordError => error
      @failures << "#{name}: the check stopped: #{error.class}: #{error.message}"
      expected.kind
    end

    # Runs one side on an empty database and returns its steps.
    def observe(directory)
      @database.reset
      # Rails loads each file again. A constant from the other side would keep
      # its class settings, such as disable_ddl_transaction!.
      Dir.children(directory).each do |file|
        constant = file.delete_suffix(".rb").sub(/\A\d+_/, "").camelize
        Object.send(:remove_const, constant) if Object.const_defined?(constant, false)
      end
      context = ActiveRecord::MigrationContext.new(directory)
      baseline, *versions = context.migrations.map(&:version)
      steps = [step("baseline") { context.up(baseline) }]
      raise Failure, "the baseline failed: #{steps.first.error}" if steps.first.error

      versions.each do |version|
        steps << step("migrate to #{version}") { context.up(version) }
        return steps if steps.last.error
      end
      raise Failure, "a second migrate ran a migration" unless context.up.empty?

      steps << step("insert") { connection.execute("INSERT INTO accounts (name) VALUES ('new')") } if connection.table_exists?("accounts")
      steps << step("roll back") { context.down(baseline) }
      return steps if steps.last.error

      steps << step("migrate again") { context.up }
    end

    def step(label)
      error = nil
      begin
        yield
      rescue StandardError, NotImplementedError => raised
        # Rails wraps the error of a migration in a RuntimeError.
        raised = raised.cause if raised.instance_of?(StandardError) && raised.cause
        error = StoppedBy.new(name: raised.class.name, text: raised.is_a?(NoMethodError) ? raised.name.to_s : raised.message)
      end
      Step.new(label:, error:, state:)
    end

    def state
      connection.schema_cache.clear!
      schema = StringIO.new
      ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, schema)
      {
        "schema.rb" => schema.string,
        "catalog" => @database.catalog,
        "rows" => (DATA_TABLES & connection.tables).to_h { |table| [table, rows(table)] },
        "versions" => ActiveRecord::Base.connection_pool.schema_migration.versions,
      }
    end

    # The two sides run some seconds apart, so a time that a CURRENT_TIMESTAMP
    # default wrote in this run becomes one mark.
    def rows(table)
      connection.select_all("SELECT * FROM #{table} ORDER BY id").to_a.map do |row|
        row.transform_values { |value| recent_time?(value) ? "a time of this run" : value }
      end
    end

    def recent_time?(value)
      time = value.is_a?(String) && value.match?(/\A\d{4}-\d\d-\d\d \d\d:\d\d:\d\d/) ? Time.parse("#{value} UTC") : value
      time.is_a?(Time) && (Time.now - time).abs < 3600
    end

    def connection = @database.connection

    # The first step in which the generated file and the Rails file differ.
    def difference(rails, haxe, expected)
      rails.zip(haxe).each do |wanted, found|
        return "the generated migration does not reach \"#{wanted.label}\"" unless found
        next if wanted.state == found.state && same_error?(wanted.error, found.error, expected)

        lines = ["generated Ruby differs from Rails at \"#{wanted.label}\""]
        lines << "  rails error: #{wanted.error.inspect}\n  haxe error:  #{found.error.inspect}" unless same_error?(wanted.error, found.error, expected)
        wanted.state.each do |part, value|
          next if value == found.state.fetch(part)

          left, right = [value, found.state.fetch(part)].map { |side| side.is_a?(String) ? side.lines.map(&:strip) : side.to_a.flatten(1).map(&:to_s) }
          lines << "  #{part}\n    rails: #{(left - right).join("\n           ")}\n    haxe:  #{(right - left).join("\n           ")}"
        end
        return lines.join("\n")
      end
      nil
    end

    # Both sides must stop with the expected error. The text can differ beyond
    # that: a guard stops at the list of constraints, a plain call at the add.
    def same_error?(wanted, found, expected)
      return wanted.nil? && found.nil? if wanted.nil? || found.nil?

      wanted.name == found.name && (wanted.text == found.text || (expected.text.present? && found.text.include?(expected.text)))
    end

    # Absolute facts: equal files that both do nothing must not pass.
    def unexpected(steps, expected)
      baseline = steps.first
      migrated = steps.reverse.find { |step| step.label.start_with?("migrate to") }
      rolled_back = steps.find { |step| step.label == "roll back" }
      case expected.kind
      when :refused
        return "expected a refusal, but the migration ran" unless migrated.error
        return "stopped by #{migrated.error}, expected #{expected.error} #{expected.text.inspect}" unless matches?(migrated.error, expected)

        changed = content(migrated) != content(baseline)
        return "a refused migration #{changed ? "left changes" : "left no change"}, expected partial: #{expected.partial}" if changed != expected.partial
        return "a DDL transaction left changes" if changed && @database.ddl_transactions?
      when :no_rollback
        return "stopped by #{migrated.error}" if migrated.error
        return "expected the rollback to stop with #{expected.error}, got #{rolled_back.error.inspect}" unless rolled_back.error && matches?(rolled_back.error, expected)
      else
        # The database can refuse the row; both sides must then agree on it.
        stopped = steps.find { |step| step.error && step.label != "insert" }
        return "stopped at \"#{stopped.label}\" by #{stopped.error}" if stopped

        changed = content(migrated) != content(baseline)
        return "the migration #{changed ? "changed" : "did not change"} the database" if changed != (expected.kind == :changes)
        return "the rollback did not restore the start schema" unless schema_lines(rolled_back) == schema_lines(baseline)
        return "the second migration built another schema" unless schema_lines(steps.last) == schema_lines(migrated)
      end
      nil
    end

    def matches?(error, expected) = error.name == expected.error && error.text.include?(expected.text)

    def content(step)
      [schema_lines(step), step.state.fetch("rows"), step.state.fetch("catalog").to_s.gsub(/"\d{14}"/, "")]
    end

    # A column that a rollback adds again is the last one of its table, so the
    # lines are compared without their order. The first line has the version.
    def schema_lines(step)
      step.state.fetch("schema.rb").lines.map(&:strip).reject { |line| line.start_with?("ActiveRecord::Schema[") }.sort
    end
  end
end

begin
  mode, work, generated = ARGV
  expected = JSON.parse(File.read(File.join(REPOSITORY_ROOT, "lib/hxruby/support_matrix.json"))).dig("railsHx", "verifiedRuntime", "railsVersion")
  unless ActiveRecord.version.to_s == expected
    raise MigrationDatabaseParity::Failure, "the bundle has ActiveRecord #{ActiveRecord.version}; the support matrix verifies #{expected}"
  end

  if mode == "prepare"
    MigrationDatabaseParity::Preparation.new(work, generated).run
  else
    MigrationDatabaseParity::Runner.new(mode, work).run
  end
rescue MigrationDatabaseParity::Failure, ActiveRecord::ActiveRecordError => error
  warn "[migration-databases] FAILED #{mode}: #{error.message}"
  exit 1
end
