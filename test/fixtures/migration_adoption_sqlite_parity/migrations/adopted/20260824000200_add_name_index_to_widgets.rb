# add_index only, on a column that the Rails-owned baseline created.
class AddNameIndexToWidgets < ActiveRecord::Migration[7.1]
  def change
    add_index :widgets, :name, name: "index_widgets_on_name"
  end
end
