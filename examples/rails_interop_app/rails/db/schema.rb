ActiveRecord::Schema[7.1].define(version: 2026_01_01_000000) do
  create_table "products", force: :cascade do |t|
    t.string "name", null: false
    t.integer "price_cents", null: false
    t.boolean "is_listed", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end
end
