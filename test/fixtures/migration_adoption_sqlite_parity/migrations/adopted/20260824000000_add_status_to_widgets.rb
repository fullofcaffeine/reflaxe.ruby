# Tracer from docs/railshx-migration-adoption-authority.md: one add_column and
# one add_index, with a literal default so existing and new rows can be compared.
class AddStatusToWidgets < ActiveRecord::Migration[7.1]
  def change
    add_column :widgets, :status, :string, default: "pending", null: false
    add_index :widgets, :status, name: "index_widgets_on_status"
  end
end
