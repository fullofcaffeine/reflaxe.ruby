ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table :boards, force: true do |t|
    t.string :title, null: false
    t.timestamps
  end
  create_table :cards, force: true do |t|
    t.string :name, null: false
    t.integer :board_id, null: false
    t.timestamps
  end
end
