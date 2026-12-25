ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table :people, force: true do |t|
    t.string :name, null: false
    t.string :password_digest, null: false
  end
  create_table :profiles, force: true do |t|
    t.string :city, null: false
    t.integer :person_id, null: false
  end
  create_table :projects, force: true do |t|
    t.string :title, null: false
    t.string :stage, null: false
    t.decimal :budget, precision: 10, scale: 2, null: false
    t.date :due_on
    t.datetime :opened_at
    t.json :steps, null: false, default: []
    t.integer :lead_id
  end
  create_table :tasks, force: true do |t|
    t.string :name, null: false
    t.decimal :estimate, precision: 6, scale: 2
    t.integer :project_id, null: false
    t.integer :owner_id, null: false
  end
end
