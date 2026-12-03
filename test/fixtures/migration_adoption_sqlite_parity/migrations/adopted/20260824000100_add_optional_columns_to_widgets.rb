# add_column only. Covers the option shapes that adoption accepts: no options,
# default only, both options in the other order, an empty default, and a
# default that needs Ruby, Haxe, and SQL escaping. An explicit `null: true` is
# in migrations/refused_round_trip because the dry-run refuses it.
class AddOptionalColumnsToWidgets < ActiveRecord::Migration[7.1]
  def change
    add_column :widgets, :note, :string
    add_column :widgets, :label, :string, default: "none"
    add_column :widgets, :suffix, :string, default: ""
    add_column :widgets, :motto, :string, null: false, default: "it's \"quoted\" \\ café \#{x} $y"
  end
end
