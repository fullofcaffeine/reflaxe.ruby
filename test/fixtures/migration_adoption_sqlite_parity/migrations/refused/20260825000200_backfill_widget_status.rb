# Outside the catalog: SQL and any call other than add_column and add_index.
class BackfillWidgetStatus < ActiveRecord::Migration[7.1]
  def change
    add_column :widgets, :status, :string, default: "pending", null: false
    execute "UPDATE widgets SET status = 'legacy'"
  end
end
