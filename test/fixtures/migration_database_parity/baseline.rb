# Rails-owned start state of every scenario: two related tables with rows.
class CreateParityTables < ActiveRecord::Migration[7.1]
  def change
    create_table :accounts do |t|
      t.string :name, null: false
      t.string :code, limit: 20
      t.integer :rank
      t.text :notes
    end
    create_table :widgets do |t|
      t.bigint :account_id
      t.string :title, null: false, default: "untitled"
      t.string :sku, limit: 40
      t.string :brand, limit: 40
      t.integer :priority
      t.decimal :price, precision: 10, scale: 2
    end
    # MySQL would create this index for a foreign key and keep it on rollback.
    add_index :widgets, :account_id
    add_index :widgets, :sku, name: "index_widgets_on_sku"
    reversible do |dir|
      dir.up do
        rank = quote_column_name("rank") # a reserved word in MySQL 8
        execute "INSERT INTO accounts (name, code, #{rank}) VALUES ('first', 'a-1', 1), ('second', NULL, NULL)"
        execute "INSERT INTO widgets (account_id, title, sku, priority, price) VALUES (1, 'gear', 's-1', 3, 12.50), (NULL, 'cog', NULL, NULL, NULL)"
      end
    end
  end
end
