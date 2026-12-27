# Runs the generated migrations of this fixture on SQLite with real
# ActiveRecord: up, down, and up again, on a table with rows.
#
# The snapshot owns the generated text. This script owns what only a database
# can show: each foreign key has the column and the table of the association
# and refuses a wrong row, the backfill gives each row its own text, and a
# rollback restores the schema.
output_root = File.expand_path(ARGV.fetch(0))

require "active_record"
require "sqlite3"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Migration.verbose = false

CONNECTION = ActiveRecord::Base.lease_connection
MIGRATIONS = ActiveRecord::MigrationContext.new(File.join(output_root, "db/migrate"))
BLOG, _, _, RENAMED, BACKFILLED, NAMED = MIGRATIONS.migrations.map(&:version)

def check(label, actual, expected)
  raise "#{label}: got #{actual.inspect}, expected #{expected.inspect}" unless actual == expected

  puts "ok #{label}"
end

def raises(label, error)
  yield
  raise "#{label}: nothing was raised"
rescue error
  puts "ok #{label}"
end

def foreign_keys(table) = CONNECTION.foreign_keys(table).map { |key| [key.column, key.to_table, key.primary_key] }.sort

def insert(table, values)
  columns = values.keys.map { |name| CONNECTION.quote_column_name(name) }.join(", ")
  CONNECTION.execute("INSERT INTO #{table} (#{columns}) VALUES (#{values.values.map { |value| CONNECTION.quote(value) }.join(", ")})")
end

def schema
  dump = StringIO.new
  ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, dump)
  dump.string.lines.reject { |line| line.start_with?("ActiveRecord::Schema[") }.join
end

post_keys = [
  %w[account_id billing_accounts id], %w[editor_ref users id], %w[owner_id users id],
  %w[paper_id papers id], %w[parent_id posts id], %w[reviewer_id users id],
]

MIGRATIONS.up(BLOG)
check("each foreign key has the column and the table of its association", foreign_keys(:posts), post_keys)
check("the database has the same keys", CONNECTION.select_rows("PRAGMA foreign_key_list(posts)").map { |row| [row[3], row[2], row[4]] }.sort, post_keys)
check("the id of a String key is not a number", CONNECTION.columns(:papers).find { |column| column.name == "id" }.sql_type, "uuid")
check("a unique key column has a unique index", CONNECTION.indexes(:posts).find { |index| index.columns == ["reviewer_id"] }.unique, true)
check("the key column has one index", CONNECTION.indexes(:posts).count { |index| index.columns == ["owner_id"] }, 1)
insert(:users, id: 1, name: "ada")
insert(:papers, id: "7f9c2c4e", name: "notes")
insert(:billing_accounts, id: 1, name: "lab")
insert(:posts, id: 1, owner_id: 1, reviewer_id: 1, editor_ref: 1, paper_id: "7f9c2c4e", account_id: 1)
insert(:posts, id: 2, owner_id: 1, parent_id: 1)
[{ owner_id: 9 }, { owner_id: 1, editor_ref: 9 }, { owner_id: 1, parent_id: 9 }, { owner_id: 1, paper_id: "none" }].each do |values|
  raises("the database refuses #{values.keys.last} without its row", ActiveRecord::InvalidForeignKey) { insert(:posts, values) }
end

MIGRATIONS.up(RENAMED)
now = "2026-04-01 00:00:00"
titles = ["it's", "it's", "a \#{1}", "\\", "ok"]
titles.each { |title| insert(:notes, heading: title, created_at: now, updated_at: now) }
# A column `type` must not make Rails look for a subclass.
CONNECTION.add_column(:notes, :type, :string, default: "Gone")
before_backfill = schema

MIGRATIONS.up(BACKFILLED)
rows = CONNECTION.select_rows("SELECT heading, body, slug, updated_at FROM notes ORDER BY id")
check("the backfill copies a column", rows.map { |row| row[1] }, titles)
check("the backfill gives each row its own text", rows.map { |row| row[2] }, titles.each_with_index.map { |title, index| "#{title}-'\#{id}'-#{index + 1}" })
check("the backfill does not touch the rows", rows.map { |row| row[3] }.uniq, [now])
check("no app model exists", Object.const_defined?(:Note), false)
MIGRATIONS.down(RENAMED)
check("the rollback removes the filled columns", schema, before_backfill)
check("the rollback keeps the rows", CONNECTION.select_value("SELECT COUNT(*) FROM notes"), titles.length)

MIGRATIONS.up
named = CONNECTION.foreign_keys(:posts).select { |key| key.column == "owner_id" }
check("the named foreign key replaces the unnamed one", named.length, 1)
check("the other foreign keys stay", foreign_keys(:posts), post_keys)
latest = schema
check("db/schema.rb has the key once", latest.scan(/^  add_foreign_key "posts", "users", column: "owner_id"/).length, 1)
MIGRATIONS.down(BACKFILLED)
check("the rollback restores the unnamed key", foreign_keys(:posts), post_keys)
CONNECTION.execute("DELETE FROM posts")
MIGRATIONS.down(0)
check("the rollback removes each table", CONNECTION.tables - %w[schema_migrations ar_internal_metadata], [])
MIGRATIONS.up
CONNECTION.add_column(:notes, :type, :string, default: "Gone")
check("the second run makes the same schema", schema.lines.sort, latest.lines.sort)
