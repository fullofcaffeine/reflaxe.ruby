# Ordering case. The calls alternate between two tables, an index comes before
# any column, and two indexes need a column that an earlier call in the same
# migration adds. A reordered translation fails or changes the schema.
class ReorderWidgetAndGadgetChanges < ActiveRecord::Migration[7.1]
  def change
    add_index :gadgets, :code, name: "index_gadgets_on_code"
    add_column :widgets, :priority, :string, default: "low"
    add_column :gadgets, :state, :string
    add_index :gadgets, :state, name: "index_gadgets_on_state"
    add_index :widgets, :priority, name: "index_widgets_on_priority"
    add_column :gadgets, :zone, :string, null: false, default: "north"
  end
end
