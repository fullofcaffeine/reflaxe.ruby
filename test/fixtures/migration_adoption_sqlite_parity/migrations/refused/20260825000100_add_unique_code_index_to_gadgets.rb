# Outside the catalog: add_index admits one column and a literal name only.
class AddUniqueCodeIndexToGadgets < ActiveRecord::Migration[7.1]
  def change
    add_index :gadgets, :code, name: "index_gadgets_on_code", unique: true
  end
end
