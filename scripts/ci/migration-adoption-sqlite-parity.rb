# frozen_string_literal: true

# Behavioral oracle for static migration adoption on SQLite.
#
# The dry-run already proves that the generated Ruby parses back to the same
# operations. That check shares one parser with the translation, so it cannot
# see an error both sides make. This script is the independent check: Rails
# runs the original migrations and the compiler output on separate databases,
# and the script reads both databases with the sqlite3 gem alone.
#
# Run it through scripts/ci/migration-adoption-sqlite-parity.js, which selects
# the reference bundle and owns the skip or fail-closed dependency policy.
#
# Layout under the generated directory:
#   original/  Rails-owned baseline plus the original catalog migrations.
#   adopted/   the same baseline, the Haxe that the dry-run produced, and the
#              db/migrate files that the compiler emitted from that Haxe.
#   refused/   migrations that adoption must reject. No database is created.

require "digest"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "sqlite3"

REPOSITORY_ROOT = File.expand_path("../..", __dir__)
require File.join(REPOSITORY_ROOT, "lib/hxruby/generators/migration_adoption_dry_run")

module MigrationAdoptionSqliteParity
  FIXTURE_ROOT = File.join(REPOSITORY_ROOT, "test/fixtures/migration_adoption_sqlite_parity")
  DATABASE_PATH = "db/parity.sqlite3"
  SCHEMA_PATH = "db/schema.rb"
  HAXE_MAIN = "MigrationAdoptionParityMain"
  HAXE_PACKAGE = "migrations"
  # Tables that Rails owns for its own bookkeeping. Their rows hold timestamps,
  # so the gate compares the migration versions and not the raw rows.
  RAILS_BOOKKEEPING_TABLES = %w[ar_internal_metadata schema_migrations].freeze
  # One diagnostic code per refused fixture. The code proves that the parser
  # rejected the intended construct and not an unrelated detail of the file.
  REFUSED_DIAGNOSTICS = {
    "20260825000000_add_position_to_widgets.rb" => "column_type",
    "20260825000100_add_unique_code_index_to_gadgets.rb" => "unknown_option",
    "20260825000200_backfill_widget_status.rb" => "unknown_call",
  }.freeze
  # Admitted by the parser, then refused when the generated Ruby does not parse
  # back to the same operations. The value is part of the expected message.
  ROUND_TRIP_REFUSALS = {
    "20260825000300_add_nickname_to_widgets.rb" => "generated Ruby operations differ from the admitted source",
  }.freeze
  MOTTO_DEFAULT = "it's \"quoted\" \\ café \#{x} $y"

  class Failure < StandardError; end

  RailsRun = Data.define(:success, :output)

  # Fails the gate if adoption reaches the compiler for a refused migration.
  class ForbiddenCompiler
    def compile(**)
      raise Failure, "adoption reached the Haxe compiler for a migration it must refuse"
    end
  end

  class Gate
    def initialize(generated_root)
      @generated_root = File.expand_path(generated_root)
      @original = File.join(@generated_root, "original")
      @adopted = File.join(@generated_root, "adopted")
      @refused = File.join(@generated_root, "refused")
      @baseline_files = fixture_files("baseline")
      @adopted_files = fixture_files("adopted")
      @refused_files = fixture_files("refused")
      @round_trip_refused_files = fixture_files("refused_round_trip")
      @baseline_version = version_of(@baseline_files.fetch(0))
      @adopted_versions = @adopted_files.map { |file| version_of(file) }
      @steps = 0
    end

    def run
      check_runtime_pins
      prepare_applications
      refuse_unsupported_migrations
      adopt_and_compile
      compare_runtime_behavior
      puts "[migration-adoption-parity] OK: #{@adopted_files.length} adopted migrations match their originals " \
        "across #{@steps} compared Rails steps; #{@refused_files.length} unsupported migrations were refused " \
        "before compilation and #{@round_trip_refused_files.length} at the round trip, all before any database existed."
    end

    private

    # --- setup ---------------------------------------------------------------

    def check_runtime_pins
      matrix = JSON.parse(File.read(File.join(REPOSITORY_ROOT, "lib/hxruby/support_matrix.json")))
      expected_rails = matrix.fetch("railsHx").fetch("verifiedRuntime").fetch("railsVersion")
      rails = Gem.loaded_specs["rails"]&.version&.to_s
      unless rails == expected_rails
        raise Failure, "the bundle provides Rails #{rails.inspect}; the support matrix verifies #{expected_rails}"
      end

      puts "[migration-adoption-parity] Rails #{rails}, sqlite3 gem #{SQLite3::VERSION}, " \
        "SQLite #{SQLite3::SQLITE_VERSION}, Ruby #{RUBY_VERSION}"
    end

    def prepare_applications
      [@original, @adopted, @refused].each do |application|
        FileUtils.mkdir_p(application)
        FileUtils.cp_r(File.join(FIXTURE_ROOT, "app", "."), application)
        install_migrations(application, "baseline", @baseline_files)
      end
      install_migrations(@original, "adopted", @adopted_files)
      install_migrations(@refused, "refused", @refused_files)
      install_migrations(@refused, "refused_round_trip", @round_trip_refused_files)
      # The dry-run compiles with `-lib reflaxe.ruby`, as it does in a real
      # application. Point that library at this checkout.
      [@original, @refused].each do |application|
        command!(["haxelib", "newrepo"], chdir: application)
        command!(["haxelib", "dev", "reflaxe.ruby", REPOSITORY_ROOT], chdir: application)
      end
    end

    def install_migrations(application, group, files)
      target = File.join(application, "db", "migrate")
      FileUtils.mkdir_p(target)
      files.each { |file| FileUtils.cp(File.join(FIXTURE_ROOT, "migrations", group, file), target) }
    end

    def fixture_files(group)
      files = Dir.children(File.join(FIXTURE_ROOT, "migrations", group)).sort
      raise Failure, "fixture group #{group} is empty" if files.empty?

      files
    end

    def version_of(file)
      file[/\A\d{14}/] || raise(Failure, "fixture #{file} has no migration timestamp")
    end

    # --- adoption ------------------------------------------------------------

    def refuse_unsupported_migrations
      unless REFUSED_DIAGNOSTICS.keys.sort == @refused_files
        raise Failure, "refused fixtures and their expected diagnostics differ"
      end

      before = tree_snapshot(@refused)
      dry_run = internal(:MigrationAdoptionDryRun).new(@refused, compiler: ForbiddenCompiler.new)
      @refused_files.each do |file|
        begin
          dry_run.run("db/migrate/#{file}")
        rescue internal(:MigrationParserError) => error
          expected = REFUSED_DIAGNOSTICS.fetch(file)
          unless error.diagnostic.code == expected
            raise Failure, "#{file} was refused with [#{error.diagnostic.code}], expected [#{expected}]"
          end
          next
        end
        raise Failure, "adoption accepted #{file}, which is outside the catalog"
      end

      unless ROUND_TRIP_REFUSALS.keys.sort == @round_trip_refused_files
        raise Failure, "round-trip refusal fixtures and their expected messages differ"
      end
      compiling_dry_run = internal(:MigrationAdoptionDryRun).new(@refused)
      @round_trip_refused_files.each do |file|
        begin
          compiling_dry_run.run("db/migrate/#{file}")
        rescue internal(:MigrationAdoptionDryRunError) => error
          next if error.message.include?(ROUND_TRIP_REFUSALS.fetch(file))

          raise Failure, "#{file} was refused for another reason: #{error.message}"
        end
        raise Failure, "adoption accepted #{file}; move it to migrations/adopted so Rails compares it"
      end

      raise Failure, "a refused adoption changed the application" unless tree_snapshot(@refused) == before
      if File.exist?(File.join(@refused, DATABASE_PATH))
        raise Failure, "a refused adoption created a database"
      end
    end

    def adopt_and_compile
      before = tree_snapshot(@original)
      dry_run = internal(:MigrationAdoptionDryRun).new(@original)
      results = @adopted_files.map { |file| dry_run.run("db/migrate/#{file}") }
      raise Failure, "the dry-run changed the Rails-owned application" unless tree_snapshot(@original) == before

      source_root = File.join(@adopted, "src_haxe")
      class_names = @adopted_files.map { |file| class_name_of(file) }
      FileUtils.mkdir_p(File.join(source_root, HAXE_PACKAGE))
      results.zip(class_names).each do |result, class_name|
        File.binwrite(File.join(source_root, HAXE_PACKAGE, "#{class_name}.hx"), result.haxe_source)
      end
      File.binwrite(File.join(source_root, "#{HAXE_MAIN}.hx"), main_source(class_names))

      # One ordinary application compile of every adopted migration. It is
      # separate from the per-file compile inside the dry-run.
      command!([
        ENV.fetch("HXRUBY_HAXE", "haxe"),
        "-D", "ruby_output=#{@adopted}",
        "-D", "reflaxe_ruby_rails",
        "-D", "reflaxe_runtime",
        "-D", "reflaxe_ruby_profile=ruby_first",
        "-cp", source_root,
        "-cp", File.join(REPOSITORY_ROOT, "src"),
        "-cp", File.join(REPOSITORY_ROOT, "vendor", "reflaxe", "src"),
        "--macro", "reflaxe.ruby.CompilerBootstrap.Start()",
        "--macro", "reflaxe.ruby.CompilerInit.Start()",
        "-main", HAXE_MAIN,
      ], chdir: REPOSITORY_ROOT)

      results.each do |result|
        generated_path = File.join(@adopted, result.source_path)
        generated = File.exist?(generated_path) ? File.binread(generated_path) : nil
        # The bytes Rails runs must be the bytes whose digest the reviewer saw.
        unless generated == result.generated_ruby_source.b &&
            Digest::SHA256.hexdigest(generated) == result.generated_ruby_sha256
          raise Failure, "#{result.source_path}: the application compile differs from the dry-run report"
        end
        # A byte-identical file would make the comparison below compare the
        # original with itself. The compiler header makes the files differ.
        if generated == File.binread(File.join(@original, result.source_path))
          raise Failure, "#{result.source_path}: generated Ruby is byte-identical to the original"
        end
        command!([RbConfig.ruby, "-c", generated_path], chdir: @adopted)
      end

      unless migration_files(@adopted) == migration_files(@original)
        raise Failure, "the adopted application does not hold the same migration file names as the original"
      end
    end

    def class_name_of(file)
      File.basename(file, ".rb").sub(/\A\d{14}_/, "").split("_").map(&:capitalize).join
    end

    def main_source(class_names)
      lines = class_names.map { |name| "import #{HAXE_PACKAGE}.#{name};" }
      lines.concat(["", "class #{HAXE_MAIN} {", "\tstatic function main():Void {"])
      # A typed reference keeps each migration class in the compilation. A
      # migration compiles to a db/migrate file and has no Ruby constant, so
      # the reference is typed only.
      class_names.each_with_index do |name, index|
        lines << "\t\tvar migration#{index}:Class<#{name}> = null;"
      end
      lines.concat(["\t}", "}", ""])
      lines.join("\n")
    end

    def migration_files(application)
      Dir.children(File.join(application, "db", "migrate")).sort
    end

    # --- runtime comparison ---------------------------------------------------

    def compare_runtime_behavior
      all_versions = [@baseline_version, *@adopted_versions]

      step("baseline migration", "db:migrate", "VERSION" => @baseline_version)
      both_databases do |database|
        database.execute("INSERT INTO widgets (name) VALUES ('existing')")
        database.execute("INSERT INTO gadgets (code) VALUES ('g-existing')")
      end
      baseline = compare("baseline rows")
      expect(baseline.fetch("versions") == [@baseline_version], "baseline version was not recorded")

      @adopted_versions.each_with_index do |version, index|
        step("migrate up to #{version}", "db:migrate", "VERSION" => version)
        expect(compare("after #{version}").fetch("versions") == all_versions.first(index + 2),
          "#{version} was not recorded after its migration")
      end

      # Rows written after the migrations take the new defaults. The update
      # gives the later redo and rollback steps non-default data to handle.
      both_databases do |database|
        database.execute("INSERT INTO widgets (name) VALUES ('new')")
        database.execute("INSERT INTO gadgets (code) VALUES ('g-new')")
        database.execute("UPDATE widgets SET priority = 'high', note = 'kept', status = 'done' WHERE name = 'existing'")
      end
      migrated = compare("rows after all migrations")
      expect_migrated_facts(migrated)

      second = step("second db:migrate", "db:migrate")
      expect(!second.output.include?("migrat"), "a second db:migrate ran a migration again:\n#{second.output}")
      expect(compare("after second db:migrate") == migrated, "a second db:migrate changed the database")

      step("redo the last migration", "db:migrate:redo")
      redone = compare("after db:migrate:redo")
      expect(redone.fetch("versions") == all_versions, "db:migrate:redo changed the recorded versions")
      expect(redone.fetch("structure") == migrated.fetch("structure"), "db:migrate:redo changed the schema")

      @adopted_versions.reverse.each_with_index do |version, index|
        step("roll back #{version}", "db:rollback")
        remaining = all_versions.first(all_versions.length - index - 1)
        expect(compare("after rollback of #{version}").fetch("versions") == remaining,
          "rolling back #{version} left the wrong versions")
      end
      rolled_back = compare("after every rollback")
      expect(rolled_back.fetch("structure") == baseline.fetch("structure"), "full rollback did not restore the baseline schema")
      expect(rolled_back.fetch("schema_rb") == baseline.fetch("schema_rb"), "full rollback did not restore db/schema.rb")
      expect(rolled_back.fetch("rows").fetch("widgets") == [
        { "id" => 1, "name" => "existing" },
        { "id" => 2, "name" => "new" },
      ], "full rollback did not keep the widget rows")

      step("migrate again after rollback", "db:migrate")
      again = compare("after the repeated migration")
      expect(again.fetch("versions") == all_versions, "the repeated migration did not record every version")
      expect(again.fetch("structure") == migrated.fetch("structure"), "the repeated migration built a different schema")
    end

    # Absolute facts about the compiler output. Parity alone would also pass if
    # both applications did nothing.
    def expect_migrated_facts(state)
      widgets = state.fetch("structure").fetch("widgets")
      columns = widgets.fetch("columns").to_h { |column| [column.fetch("name"), column] }
      status = columns.fetch("status")
      expect(status.fetch("type") == "varchar" && status.fetch("notnull") == 1 && status.fetch("dflt_value") == "'pending'",
        "widgets.status is not a required string with the pending default: #{status}")
      expect(columns.fetch("note").fetch("notnull") == 0 && columns.fetch("note").fetch("dflt_value").nil?,
        "widgets.note is not an optional string without a default")
      expect(widgets.fetch("indexes").any? { |index| index.fetch("name") == "index_widgets_on_status" && index.fetch("columns") == ["status"] },
        "index_widgets_on_status is missing")
      gadget_indexes = state.fetch("structure").fetch("gadgets").fetch("indexes").map { |index| index.fetch("name") }
      expect(gadget_indexes == %w[index_gadgets_on_code index_gadgets_on_state], "gadget indexes are #{gadget_indexes}")

      existing, added = state.fetch("rows").fetch("widgets")
      expect(existing.fetch("name") == "existing" && existing.fetch("label") == "none" && existing.fetch("motto") == MOTTO_DEFAULT,
        "the existing widget row did not take the defaults: #{existing}")
      expect(added == {
        "id" => 2, "name" => "new", "status" => "pending", "note" => nil, "label" => "none",
        "suffix" => "", "motto" => MOTTO_DEFAULT, "priority" => "low",
      }, "the new widget row did not take the defaults: #{added}")
    end

    def step(label, task, variables = {})
      # VERSION and STEP steer Rails migration tasks. Clear inherited values.
      environment = { "RAILS_ENV" => "development", "VERSION" => nil, "STEP" => nil }.merge(variables)
      # The two applications share nothing, so their Rails processes run together.
      original, adopted = [@original, @adopted].map do |application|
        Thread.new do
          stdout, stderr, status = Open3.capture3(environment, RbConfig.ruby, "bin/rails", task, chdir: application)
          RailsRun.new(success: status.success?, output: stdout + stderr)
        end
      end.map(&:value)
      unless original.success
        raise Failure, "#{label}: Rails failed on the ORIGINAL migrations, so the fixture is wrong:\n#{original.output}"
      end
      unless adopted.success
        raise Failure, "#{label}: Rails failed on the ADOPTED migrations only:\n#{adopted.output}"
      end
      unless migration_events(original) == migration_events(adopted)
        raise Failure, "#{label}: Rails ran different migrations or directions.\n" \
          "--- original\n#{original.output}\n--- adopted\n#{adopted.output}"
      end
      original
    end

    # Which migrations Rails ran and in which direction, for example
    # "20260824000000 AddStatusToWidgets: reverted". The call lines that Rails
    # also prints repeat the source text: adoption writes options in one fixed
    # order, so those lines can differ while the database result is the same.
    def migration_events(run)
      run.output.scan(/^== (\d{14} \w+: \w+)/).flatten
    end

    def compare(label)
      @steps += 1
      original = database_state(@original)
      adopted = database_state(@adopted)
      return original if original == adopted

      differences = original.keys.reject { |key| original[key] == adopted[key] }.map do |key|
        "#{key}:\n--- original\n#{JSON.pretty_generate(original[key])}\n--- adopted\n#{JSON.pretty_generate(adopted[key])}"
      end
      raise Failure, "PARITY DIFFERENCE #{label}:\n#{differences.join("\n")}"
    end

    def both_databases
      [@original, @adopted].each do |application|
        database = SQLite3::Database.new(File.join(application, DATABASE_PATH))
        begin
          yield database
        ensure
          database.close
        end
      end
    end

    # Everything the gate compares, read without ActiveRecord. No value here
    # depends on the run: bookkeeping rows with timestamps are left out.
    def database_state(application)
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

    def table_structure(database, table)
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

    def quote(identifier)
      %("#{identifier.gsub('"', '""')}")
    end

    # --- helpers --------------------------------------------------------------

    def expect(condition, message)
      raise Failure, message unless condition
    end

    def internal(name)
      HXRuby::Generators.const_get(name, false)
    end

    def command!(command, chdir:)
      stdout, stderr, status = Open3.capture3(*command, chdir: chdir)
      return stdout if status.success?

      raise Failure, "#{command.join(" ")} failed:\n#{stdout}#{stderr}"
    rescue Errno::ENOENT => error
      raise Failure, "#{command.first} is required for the migration parity gate: #{error.message}"
    end

    def tree_snapshot(application)
      Dir.glob(File.join(application, "**", "*"), File::FNM_DOTMATCH)
        .reject { |path| [".", ".."].include?(File.basename(path)) }
        .sort
        .map do |path|
          relative = path.delete_prefix("#{application}/")
          File.file?(path) ? "file:#{relative}:#{Digest::SHA256.file(path).hexdigest}" : "directory:#{relative}"
        end
    end
  end
end

begin
  MigrationAdoptionSqliteParity::Gate.new(ARGV.fetch(0)).run
rescue MigrationAdoptionSqliteParity::Failure, HXRuby::Generators::Error => error
  warn "[migration-adoption-parity] FAILED: #{error.message}"
  exit 1
end
