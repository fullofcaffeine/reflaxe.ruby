# frozen_string_literal: true

# The scenario table of `npm run test:migration-databases`. Each row runs on
# SQLite, PostgreSQL, and MySQL.
#
# `rails` is the hand-written body of `change`: what a Rails author writes for
# the intent of the Haxe class with the same name in src_haxe/Scenarios.hx.
# Write it from the intent. Do not copy the generated file.
#
# The expected result on each database is one of these. All of them require the
# same result, and the same state, from both files.
#
#   CHANGES (the default)  the migration changes the database, rolls back to the
#                          start schema, and migrates again
#   UNCHANGED              it runs and rolls back, but the schema and the rows
#                          stay as they were
#   refused(...)           it stops with this error. SQLite and PostgreSQL undo
#                          the whole migration; MySQL has no DDL transaction, so
#                          `partial: true` says that earlier operations stay.
#   no_rollback(...)       it runs, and the rollback stops with this error
#
# A NoMethodError is matched by the method name, any other error by a part of
# its message. Do not match text that Ruby writes: it differs between versions.
module MigrationDatabaseScenarios
  Scenario = Data.define(:name, :rails, :ddl_transaction, :expected)
  Outcome = Data.define(:kind, :error, :text, :partial)

  CHANGES = Outcome.new(kind: :changes, error: nil, text: nil, partial: false)
  UNCHANGED = Outcome.new(kind: :unchanged, error: nil, text: nil, partial: false)

  def self.refused(error, text, partial: false) = Outcome.new(kind: :refused, error:, text:, partial:)
  def self.no_rollback(error, text) = Outcome.new(kind: :no_rollback, error:, text:, partial: false)
  # The adapter has no such migration method.
  def self.no_method(name, partial: false) = refused("NoMethodError", name, partial:)
  def self.invalid(text, partial: false) = refused("ActiveRecord::StatementInvalid", text, partial:)

  def self.scenario(name, rails, ddl_transaction: true, all: CHANGES, sqlite: all, postgresql: all, mysql: all)
    Scenario.new(name:, rails:, ddl_transaction:, expected: { "sqlite" => sqlite, "postgresql" => postgresql, "mysql" => mysql })
  end

  ALL = [
    scenario("ColumnTypes", <<~'RUBY'),
      create_table :samples do |t|
        t.string :label, limit: 80, default: %q(it's "quoted" \ café), null: false
        t.text :body
        t.integer :small, limit: 2
        t.integer :plain, null: false, default: -7
        t.integer :big, limit: 8, default: 42
        t.boolean :active, null: false, default: true
        t.boolean :hidden, default: false
        t.float :ratio, default: 0.5
        t.decimal :amount, precision: 12, scale: 4, null: false, default: 10.25
        t.date :due_on, default: "2026-01-31"
        t.datetime :seen_at, precision: 3, default: "2026-01-31 10:20:30"
        t.time :opens_at
        t.binary :payload
        t.timestamps
      end
      add_index :samples, [:label, :plain]
    RUBY
    scenario("JsonColumns", "add_column :accounts, :settings, :json"),
    # MySQL accepts no literal default on a JSON or TEXT column.
    scenario("JsonDefaults", "add_column :accounts, :settings, :json, null: false, default: {}", mysql: invalid("can't have a default value")),
    scenario("JsonbColumns", <<~RUBY, sqlite: no_method("jsonb"), mysql: no_method("jsonb")),
      create_table :documents do |t|
        t.jsonb :data, null: false, default: { tags: [] }
      end
    RUBY
    scenario("UuidKeys", <<~RUBY, mysql: invalid("uuid")),
      create_table :tokens, id: :uuid do |t|
        t.string :label
      end
      create_table :token_uses do |t|
        t.references :token, type: :uuid, null: false, foreign_key: true
      end
    RUBY
    scenario("PrimaryKeys", <<~RUBY),
      create_table(:integer_keys, id: :integer) { |t| t.string :label }
      create_table(:string_keys, id: :string) { |t| t.string :label }
      create_table(:named_keys, primary_key: :named_id) { |t| t.string :label }
      create_table :composite_keys, primary_key: [:shop, :number] do |t|
        t.integer :shop, null: false
        t.integer :number, null: false
      end
      create_table(:no_keys, id: false) { |t| t.string :label }
    RUBY
    scenario("AddColumnDefaults", <<~'RUBY'),
      add_column :accounts, :status, :string, default: %q(it's "new" \ café), null: false
      add_column :accounts, :empty, :string, default: ""
      add_column :accounts, :score, :integer, default: 0, null: false
      add_column :accounts, :enabled, :boolean, default: true, null: false
      add_column :accounts, :balance, :decimal, precision: 8, scale: 2, default: 1.5
      add_column :accounts, :extra, :text
    RUBY
    scenario("ChangeColumns", <<~RUBY),
      up_only { change_column :accounts, :code, :string, limit: 60 }
      up_only { change_column :accounts, :rank, :integer, limit: 8 }
      up_only { change_column :widgets, :price, :decimal, precision: 14, scale: 3 }
      up_only { change_column :widgets, :title, :string, limit: 200, null: false, default: "none" }
      reversible do |dir|
        dir.down do
          change_column :accounts, :code, :string, limit: 20
          change_column :accounts, :rank, :integer
          change_column :widgets, :price, :decimal, precision: 10, scale: 2
          change_column :widgets, :title, :string, null: false, default: "untitled"
        end
      end
    RUBY
    scenario("ChangeColumnToOptional", <<~RUBY),
      reversible do |dir|
        dir.up do
          change_column :widgets, :title, :string, null: true
          change_column :accounts, :name, :string, null: true, limit: 90
        end
        dir.down do
          change_column :widgets, :title, :string, null: false, default: "untitled"
          change_column :accounts, :name, :string, null: false
        end
      end
    RUBY
    scenario("NullsAndDefaults", <<~RUBY),
      change_column_null :accounts, :rank, false, 5
      change_column_default :accounts, :rank, from: nil, to: 3
      change_column_default :widgets, :title, from: "untitled", to: "it's new"
      change_column_null :widgets, :title, true
    RUBY
    scenario("Renames", <<~RUBY),
      rename_column :widgets, :sku, :stock_code
      rename_index :widgets, "index_widgets_on_stock_code", "widgets_stock"
      rename_table :widgets, :parts
    RUBY
    scenario("Indexes", <<~RUBY),
      add_index :accounts, :code, unique: true
      add_index :widgets, [:account_id, :priority], order: { priority: :desc }, name: "widgets_by_priority"
      add_index :widgets, :title
      remove_index :widgets, :sku
    RUBY
    scenario("LongIndexNames", <<~RUBY),
      create_table :subscription_renewal_notices do |t|
        t.string :customer_reference_code, limit: 40
        t.string :renewal_reference_code, limit: 40
      end
      add_index :subscription_renewal_notices, [:customer_reference_code, :renewal_reference_code]
    RUBY
    scenario("TooLongIndexName", <<~RUBY, all: refused("ArgumentError", "is too long")),
      add_index :accounts, :code, name: "index_accounts_on_code_with_a_name_that_is_longer_than_each_database_allows"
    RUBY
    # Rails ignores `using: :gin`, `include`, and `nulls_not_distinct` on SQLite and
    # builds plain indexes. MySQL stops at the column type.
    scenario("PostgresqlIndexes", <<~RUBY, mysql: invalid("jsonb")),
      add_column :accounts, :data, :jsonb
      add_index :accounts, :data, name: "accounts_data", using: :gin, opclass: :jsonb_path_ops
      add_index :accounts, :code, name: "accounts_code", unique: true, include: :name, nulls_not_distinct: true
    RUBY
    scenario("ConcurrentIndexes", "add_index :accounts, :code, algorithm: :concurrently", ddl_transaction: false, sqlite: refused("ArgumentError", "Algorithm must be one of"), mysql: refused("ArgumentError", "Algorithm must be one of")),
    scenario("MysqlIndexes", <<~RUBY, sqlite: invalid("syntax error"), postgresql: invalid("syntax error")),
      add_index :accounts, :notes, name: "accounts_notes_text", type: :fulltext
      add_index :accounts, :notes, name: "accounts_notes_prefix", length: 12
      add_index :accounts, [:name, :code], name: "accounts_name_code", length: { name: 8, code: 4 }, algorithm: :inplace
    RUBY
    scenario("IndexLocks", "add_index :accounts, :code, lock: :none", all: refused("ArgumentError", "Unknown key: :lock")),
    scenario("ForeignKeys", <<~RUBY),
      add_foreign_key :widgets, :accounts, name: "widgets_account", on_delete: :cascade, on_update: :cascade
    RUBY
    # MySQL ignores `deferrable` and `validate`; SQLite ignores `validate`.
    scenario("DeferredForeignKeys", <<~RUBY),
      add_foreign_key :widgets, :accounts, name: "widgets_account", on_delete: :nullify, deferrable: :deferred, validate: false
    RUBY
    scenario("ValidatedForeignKeys", <<~RUBY, sqlite: no_method("validate_foreign_key"), mysql: no_method("validate_foreign_key", partial: true)),
      add_foreign_key :widgets, :accounts, name: "widgets_account", validate: false
      up_only { validate_foreign_key :widgets, :accounts }
    RUBY
    # The next three add the key and remove it again, so nothing stays.
    scenario("RemoveForeignKeyExact", <<~RUBY, all: UNCHANGED),
      add_foreign_key :widgets, :accounts, name: "widgets_account", on_delete: :cascade
      remove_foreign_key :widgets, :accounts, name: "widgets_account", on_delete: :cascade
    RUBY
    scenario("RemoveRestrictForeignKey", "# The key is added and removed again.", all: UNCHANGED),
    scenario("RemoveRestrictForeignKeyIfExists", "# The key is added and removed again.", all: UNCHANGED),
    scenario("RemoveIndexExact", <<~RUBY),
      up_only { remove_index :widgets, name: "index_widgets_on_sku" }
      reversible do |dir|
        dir.down do
          add_index :widgets, :sku, name: "index_widgets_on_sku"
        end
      end
    RUBY
    scenario("References", <<~RUBY),
      add_reference :widgets, :owner, foreign_key: { to_table: :accounts, on_delete: :nullify }, index: { name: "widgets_owner" }
      add_reference :widgets, :subject, polymorphic: true
      add_reference :widgets, :seller, index: false
      create_table :orders do |t|
        t.references :account, null: false, foreign_key: true, index: { unique: true }
        t.references :part, foreign_key: { to_table: :widgets, name: "orders_part" }
      end
    RUBY
    scenario("JoinTables", <<~RUBY),
      create_join_table :accounts, :tags, table_name: :account_tags, column_options: { null: true, index: true }
    RUBY
    scenario("CheckConstraints", <<~RUBY),
      add_check_constraint :widgets, "priority >= 0", name: "widgets_priority_positive"
    RUBY
    scenario("ValidatedCheckConstraints", <<~RUBY, sqlite: no_method("validate_check_constraint"), mysql: no_method("validate_check_constraint", partial: true)),
      add_check_constraint :widgets, "priority >= 0", name: "widgets_priority_positive", validate: false
      up_only { validate_check_constraint :widgets, name: "widgets_priority_positive" }
      add_check_constraint :widgets, "price >= 0", name: "widgets_price_positive", validate: false
      up_only { validate_check_constraint :widgets, name: "widgets_price_positive" }
    RUBY
    scenario("UniqueConstraints", <<~RUBY, sqlite: no_method("unique_constraint"), mysql: no_method("unique_constraint")),
      add_unique_constraint :accounts, :name, name: "accounts_name_once", deferrable: :deferred
      add_unique_constraint :accounts, :code, name: "accounts_code_once", nulls_not_distinct: true
    RUBY
    scenario("GuardedUniqueConstraints", <<~RUBY, sqlite: no_method("unique_constraint"), mysql: no_method("unique_constraint")),
      add_unique_constraint :accounts, :name, name: "accounts_name_once"
      add_unique_constraint :accounts, :code, name: "accounts_code_once"
    RUBY
    scenario("UniqueConstraintFromIndex", <<~RUBY, sqlite: no_method("unique_constraint"), mysql: no_method("unique_constraint", partial: true)),
      up_only { add_index :accounts, :code, unique: true, name: "accounts_code_index" }
      up_only { add_unique_constraint :accounts, name: "accounts_code_once", using_index: "accounts_code_index" }
      reversible { |dir| dir.down { remove_unique_constraint :accounts, name: "accounts_code_once" } }
    RUBY
    scenario("ExclusionConstraints", <<~RUBY, sqlite: no_method("exclusion_constraint"), mysql: no_method("exclusion_constraint")),
      enable_extension "btree_gist"
      add_exclusion_constraint :widgets, "priority WITH =", using: :gist, where: "priority > 0", name: "widgets_priority_once"
      add_exclusion_constraint :widgets, "sku WITH =", using: :gist, deferrable: :immediate, name: "widgets_sku_once"
    RUBY
    scenario("GuardedExclusionConstraints", <<~RUBY, sqlite: no_method("exclusion_constraint"), mysql: no_method("exclusion_constraint")),
      add_exclusion_constraint :widgets, "title WITH =", name: "widgets_title_once"
      add_exclusion_constraint :widgets, "sku WITH =", name: "widgets_sku_once"
    RUBY
    # Rails accepts the enum type calls on the other adapters and does nothing.
    scenario("EnumTypes", <<~RUBY, sqlite: UNCHANGED, mysql: UNCHANGED),
      create_enum :widget_state, %w[draft live]
      up_only { add_enum_value :widget_state, "paused", before: "live" }
      up_only { rename_enum_value :widget_state, from: "live", to: "public" }
      rename_enum :widget_state, :part_state
    RUBY
    scenario("DatabaseSchemas", <<~RUBY, sqlite: no_method("create_schema"), mysql: no_method("create_schema")),
      reversible do |dir|
        dir.up { create_schema "reports" }
        dir.down { drop_schema "reports" }
      end
    RUBY
    scenario("Comments", <<~RUBY, sqlite: refused("NotImplementedError", "does not support changing table comments")),
      create_table :remarks, comment: "All remarks" do |t|
        t.string :body, comment: "What it's about"
        t.index :body, comment: "For search"
      end
      change_table_comment :widgets, from: nil, to: "Parts we sell"
      change_column_comment :widgets, :title, from: nil, to: "Shown to buyers"
    RUBY
    scenario("BulkChangeTable", <<~RUBY),
      add_column :widgets, :color, :string, null: false, default: "red"
      add_column :widgets, :weight, :integer
      add_index :widgets, :color, name: "widgets_color"
      change_column_default :widgets, :priority, from: nil, to: 1
      remove_column :widgets, :price, :decimal, precision: 10, scale: 2
    RUBY
    scenario("GuardedTableIndexes", <<~RUBY),
      add_index :widgets, :title, name: "widgets_title"
      remove_index :widgets, :sku, name: "index_widgets_on_sku"
    RUBY
    scenario("Timestamps", <<~RUBY),
      add_timestamps :widgets, null: true, precision: 3
    RUBY
    scenario("RemoveColumnsTyped", <<~RUBY),
      remove_column :accounts, :code, :string, limit: 20
      remove_column :widgets, :brand, :string, limit: 40
      remove_column :accounts, :notes, :text
    RUBY
    # Rails 8.1 has no column or index `algorithm`/`lock` options except `algorithm` in
    # `add_index`. A removal ignores them, and its rollback then stops.
    scenario("AddColumnDdl", "add_column :accounts, :flag, :boolean, algorithm: :instant", all: refused("ArgumentError", "Unknown key: :algorithm")),
    scenario("ChangeColumnDdl", <<~RUBY, all: refused("ArgumentError", "Unknown key: :algorithm")),
      reversible do |dir|
        dir.up { change_column :accounts, :code, :string, limit: 30, algorithm: :inplace, lock: :none }
        dir.down { change_column :accounts, :code, :string, limit: 20, algorithm: :copy }
      end
    RUBY
    scenario("RenameColumnDdl", <<~RUBY, all: refused("ArgumentError", "")),
      up_only { rename_column :accounts, :code, :short_code, algorithm: :inplace }
    RUBY
    scenario("RemoveColumnDdl", "remove_column :accounts, :code, :string, limit: 20, algorithm: :inplace, lock: :none", all: no_rollback("ArgumentError", "Unknown key: :algorithm")),
    scenario("RemoveIndexDdl", "remove_index :widgets, :sku, algorithm: :inplace, lock: :none", all: no_rollback("ArgumentError", "Unknown key: :lock"), postgresql: refused("ArgumentError", "Algorithm must be one of")),
    scenario("IndexVisibility", "disable_index :widgets, :index_widgets_on_sku", sqlite: refused("NotImplementedError", "does not support disabling indexes"), postgresql: refused("NotImplementedError", "does not support disabling indexes")),
    scenario("DataChanges", <<~RUBY),
      up_only { execute "UPDATE widgets SET sku = 'none' WHERE sku IS NULL" }
      reversible { |dir| dir.down { execute "UPDATE widgets SET sku = NULL WHERE sku = 'none'" } }
    RUBY
    scenario("FailsPartWay", <<~RUBY, all: invalid("no_such_table"), mysql: invalid("no_such_table", partial: true)),
      add_column :accounts, :kept, :string
      add_column :no_such_table, :never, :string
    RUBY
    scenario("IrreversibleChange", <<~RUBY, all: no_rollback("ActiveRecord::IrreversibleMigration", "the codes are gone")),
      reversible do |dir|
        dir.up { remove_column :accounts, :code }
        dir.down { raise ActiveRecord::IrreversibleMigration, "the codes are gone" }
      end
    RUBY
    scenario("ConstraintRemoval", "# The constraint is added and removed again.", all: UNCHANGED),
    scenario("ChangeColumnToText", <<~RUBY, mysql: invalid("can't have a default value")),
      reversible do |dir|
        dir.up { change_column :widgets, :title, :text, null: false }
        dir.down { change_column :widgets, :title, :string, null: false, default: "untitled" }
      end
    RUBY
    scenario("SqlDefaults", <<~RUBY, sqlite: invalid("syntax error")),
      add_column :accounts, :joined_on, :date
      up_only { execute "ALTER TABLE accounts ALTER COLUMN joined_on SET DEFAULT (CURRENT_DATE)" }
    RUBY
    scenario("ModelTable", <<~RUBY),
      create_table :invoices do |t|
        t.string :state, null: false, default: "it's new", index: true
        t.decimal :amount, precision: 12, scale: 4, null: false, default: 10.25
        t.bigint :number, index: { unique: true }
        t.date :due_on, default: "2026-01-31"
        t.timestamps
      end
    RUBY
    scenario("ModelTableJson", <<~RUBY, mysql: invalid("can't have a default value")),
      create_table :documents do |t|
        t.json :settings, null: false, default: {}
      end
    RUBY
    scenario("JsonDefaultChanges", <<~RUBY, mysql: invalid("can't have a default value", partial: true)),
      add_column :accounts, :settings, :json
      change_column_default :accounts, :settings, from: nil, to: {}
      change_column_default :accounts, :settings, from: {}, to: { "tags" => ["it's"] }
      add_column :accounts, :state, :json
      change_column_default :accounts, :state, from: nil, to: "draft"
    RUBY
    scenario("SqlColumnDefaults", <<~RUBY),
      create_table :visits do |t|
        t.datetime :seen_at, null: false, default: -> { "(CURRENT_TIMESTAMP)" }
        t.date :seen_on, default: -> { "(CURRENT_DATE)" }
      end
    RUBY
    scenario("SqlDefaultChanges", <<~RUBY),
      add_column :accounts, :joined_on, :date
      add_column :accounts, :seen_at, :datetime
      change_column_default :accounts, :joined_on, from: nil, to: -> { "(CURRENT_DATE)" }
      change_column_default :accounts, :seen_at, from: nil, to: -> { "(CURRENT_TIMESTAMP)" }
    RUBY
    scenario("SqlDefaultAddColumn", <<~RUBY, sqlite: invalid("non-constant default")),
      add_column :accounts, :joined_on, :date, null: false, default: -> { "(CURRENT_DATE)" }
    RUBY
  ].freeze
end
