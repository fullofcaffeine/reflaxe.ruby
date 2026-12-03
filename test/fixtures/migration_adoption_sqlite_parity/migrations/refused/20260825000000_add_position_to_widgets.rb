# Outside the catalog: only the :string column type is admitted.
class AddPositionToWidgets < ActiveRecord::Migration[7.1]
  def change
    add_column :widgets, :position, :integer, null: false, default: 0
  end
end
