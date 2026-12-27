# `null: true` is the Rails default, so the compiler does not write it. The
# generated Ruby has another text and performs the same operation.
class AddNicknameToWidgets < ActiveRecord::Migration[7.1]
  def change
    add_column :widgets, :nickname, :string, null: true
  end
end
