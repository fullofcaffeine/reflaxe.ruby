# Runs the generated migrations of this fixture on a new SQLite database with
# real ActiveRecord: up, down, and up again.
#
# Rails stopped at `GrowTodos` with "duplicate column name: status" when the
# create migration also made the columns that later migrations add.
output_root = File.expand_path(ARGV.fetch(0))

require "active_record"
require "sqlite3"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Migration.verbose = false

CONNECTION = ActiveRecord::Base.lease_connection
MIGRATIONS = ActiveRecord::MigrationContext.new(File.join(output_root, "db/migrate"))

def check(label, actual, expected)
  raise "#{label}: got #{actual.inspect}, expected #{expected.inspect}" unless actual == expected

  puts "ok #{label}"
end

def state
  {
    columns: CONNECTION.columns(:todos).map(&:name).sort,
    indexes: CONNECTION.indexes(:todos).map { |index| [index.columns, index.unique] }.sort_by(&:to_s),
    keys: CONNECTION.foreign_keys(:todos).map { |key| [key.column, key.to_table] }.sort,
  }
end

expected = {
  columns: %w[code created_at id note rank reviewer_id status title updated_at user_id],
  indexes: [[%w[code], true], [%w[reviewer_id], false], [%w[status], false], [%w[title], false], [%w[user_id], false]],
  keys: [%w[reviewer_id users], %w[user_id users]],
}

MIGRATIONS.migrate
check("a new database runs all migrations", state, expected)
MIGRATIONS.down
check("the rollback removes the tables", CONNECTION.tables - %w[schema_migrations ar_internal_metadata], [])
MIGRATIONS.migrate
check("the migrations run again", state, expected)
