# Rails-owned baseline. It is outside the adoption catalog and is never adopted:
# both parity applications run these exact bytes before the compared migrations.
class CreateParityTables < ActiveRecord::Migration[7.1]
  def change
    create_table :widgets do |t|
      t.string :name, null: false
    end

    create_table :gadgets do |t|
      t.string :code, null: false
    end
  end
end
