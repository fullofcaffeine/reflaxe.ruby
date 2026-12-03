# Inside the catalog grammar, but adoption refuses it at the round trip. The
# compiler omits `null: true` because it is the Rails default, so the generated
# Ruby does not parse back to the same normalized operation. Rails treats both
# forms alike; the dry-run still stops, because it cannot prove that statically.
class AddNicknameToWidgets < ActiveRecord::Migration[7.1]
  def change
    add_column :widgets, :nickname, :string, null: true
  end
end
