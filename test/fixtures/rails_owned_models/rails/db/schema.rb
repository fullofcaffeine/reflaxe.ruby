ActiveRecord::Schema.define do
  create_table :authors, force: true do |t|
    t.string :name, null: false
  end
  create_table :books, force: true do |t|
    t.string :title, null: false
    t.string :subtitle
    t.integer :author_id
    t.integer :editor_id
    t.integer :writer_id
  end
  create_table :notes, force: true do |t|
    t.references :subject, polymorphic: true
  end
  create_table :shelves, force: true do |t|
    t.string :label, null: false
  end
  create_join_table :authors, :shelves, force: true
end
