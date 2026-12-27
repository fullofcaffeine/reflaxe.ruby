# Executes compiler-generated result adapters against real in-memory ActiveRecord.
output_root = File.expand_path(ARGV.fetch(0))

require "active_record"
require "sqlite3"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false

class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end

ActiveRecord::Schema.define do
  create_table :users do |table|
    table.string :name, null: false
  end

  create_table :todos do |table|
    table.string :title, null: false
    table.boolean :completed, null: false, default: false
    table.string :status, null: false, default: "open"
    table.text :notes
    table.integer :priority, null: false, default: 1
    table.string :review
    table.string :external_id, null: false
    table.integer :user_id, null: false
  end

  create_table :notes do |table|
    table.string :title, null: false
    table.integer :stars, null: false, default: 0
  end
end

require File.join(output_root, "app/lib/railshx/runtime/hxruby/core")
require File.join(output_root, "app/lib/railshx/runtime/hxruby/maps")
require File.join(output_root, "app/models/user")
require File.join(output_root, "app/models/todo")
require File.join(output_root, "app/models/note")
require File.join(output_root, "app/lib/railshx/generated/scope_reads")
require File.join(output_root, "app/lib/railshx/generated/structure_reads")
require File.join(output_root, "app/lib/railshx/generated/active_record_result_runtime_main")

owner = User.create!(name: "owner")
reader = User.create!(name: "reader")
Todo.create!(title: "alpha", status: "open", external_id: "alpha-1", user_id: owner.id)
Todo.create!(title: "beta", status: "open", external_id: "beta-1", user_id: reader.id)
Todo.create!(title: "gamma", status: "done", external_id: "gamma-1", user_id: owner.id)

ActiveRecordResultRuntimeMain.main

# Static variables of a model are class-level accessors that plain Ruby can
# read. The Haxe entry point above set `page_size` to 10. The compile-time ref
# tables (`Todo.f`, `Todo.a`) must not exist in Ruby.
raise "model static read #{Todo.page_size.inspect}, expected 10" unless Todo.page_size == 10
raise "model static read #{Todo.archive_after_days.inspect}, expected 30" unless Todo.archive_after_days == 30
[:f, :fields, :a, :associations].each do |ref_table|
  raise "compile-time ref table Todo.#{ref_table} was emitted" if Todo.respond_to?(ref_table)
end

# Enum abstract columns (`TodoPriority`, `ReviewState`). Haxe code passes the
# Rails enum name. These checks prove what the compile-time contract assumes:
# Rails stores the mapped integer, reads the name back, and the generated
# `case` on the attribute matches that name.
urgent = Todo.create!(title: "urgent", external_id: "urgent-1", user_id: owner.id, priority: "high", review: "pending")
stored_priority = Todo.connection.select_value("SELECT priority FROM todos WHERE id = #{urgent.id}")
raise "integer enum stored #{stored_priority.inspect}, expected 2" unless stored_priority == 2
raise "integer enum read #{urgent.reload.priority.inspect}, expected the name" unless urgent.priority == "high"
raise "enum scope missed the row" unless Todo.unscoped.with_priority("high").to_a == [urgent]
raise "enum switch returned #{urgent.priority_weight.inspect}" unless urgent.priority_weight == 3
raise "database default is not the normal priority" unless Todo.unscoped.find_by(title: "alpha").priority == "normal"
raise "nullable enum rejected nil" unless Todo.unscoped.find_by(title: "alpha").valid?
urgent.review = "rejected"
raise "validate: true accepted an unknown review state" if urgent.valid?
# A model behind a Haxe structure type (haxe_ruby-jlqg.95): a column, a list of
# records, an association, a write, and a computed method give values.
{
  "column" => [StructureReads.title(urgent), "urgent"],
  "records" => [StructureReads.titles([urgent]), ["urgent"]],
  "association" => [StructureReads.owner_name(urgent), "owner"],
  "write" => [StructureReads.rename(urgent), "urgent!"],
  "written column" => [urgent.changes.fetch("title"), ["urgent", "urgent!"]],
  "computed method" => [StructureReads.weight(urgent), 3],
  "untyped column" => [StructureReads.any_title(urgent), "urgent!"]
}.each do |label, (actual, expected)|
  raise "structure read of a #{label} gave #{actual.inspect}, expected #{expected.inspect}" unless actual == expected
end
# A name alone must never run an action: `destroy` and `save` stay methods.
actions = StructureReads.actions(urgent)
raise "an action was not a method value: #{actions.inspect}" unless actions.size == 5 && actions.all?(Method)
raise "a reflective read destroyed the record" unless Todo.unscoped.exists?(urgent.id) && !urgent.destroyed?
raise "a reflective read saved the record" unless urgent.has_changes_to_save?

# Camel-case fields of a structure are the snake-case members of the model
# (haxe_ruby-jlqg.96). The database shows that no write is lost.
moved = Todo.create!(title: "moved", external_id: "moved-1", user_id: owner.id, priority: "high")
raise "camel-case read gave #{StructureReads.owner(moved)}" unless StructureReads.owner(moved) == [owner.id, "moved-1"]
raise "untyped camel-case read gave #{StructureReads.any_owner(moved).inspect}" unless StructureReads.any_owner(moved) == owner.id
raise "camel-case call gave the wrong weight" unless StructureReads.call_weight(moved) == 3
StructureReads.move_owner(moved, reader.id)
raise "Rails sees no change: #{moved.changes}" unless moved.changes.keys.sort == %w[external_id user_id]
moved.save!
stored = Todo.connection.select_rows("SELECT user_id, external_id FROM todos WHERE id = #{moved.id}")
raise "camel-case write stored #{stored}" unless stored == [[reader.id, "moved-1-moved"]]
raise "the association did not follow the write" unless moved.user == reader
raise "postfix step gave the wrong value" unless StructureReads.step_owner(moved) == reader.id
raise "stepped to #{moved.user_id}" unless moved.user_id == reader.id + 1
StructureReads.step_untyped(moved)
raise "untyped compound write gave #{moved.attributes}" unless [moved.user_id, moved.external_id] == [reader.id + 1, "moved-1-moved-untyped"]
raise "a write left a stray variable" if moved.instance_variables.any? { |name| name.match?(/[A-Z]/) }
raise "a named action ran" unless StructureReads.named_actions(moved).all?(Method) && moved.has_changes_to_save?

# Untyped code reaches the associated record itself (haxe_ruby-jlqg.101), so
# the new name is in the database after a save.
nested = Todo.create!(title: "nested", external_id: "nested-1", user_id: owner.id)
renamed = StructureReads.rename_owner(nested)
raise "nested read gave #{renamed}" unless renamed == ["renamed!", 8]
raise "Rails sees no nested change: #{nested.user.changes}" unless nested.user.changes == {"name" => ["owner", "renamed!"]}
nested.user.save!
stored_name = Todo.connection.select_value("SELECT name FROM users WHERE id = #{owner.id}")
raise "nested write stored #{stored_name}" unless stored_name == "renamed!"
{"destroy" => :write_through_action, "priority_weight" => :write_through_computed}.each do |member, writer|
  error = begin
    StructureReads.public_send(writer, nested)
  rescue NoMethodError => lost
    lost.message
  end
  raise "a write through #{member} was silent: #{error.inspect}" unless error.to_s.include?("the Ruby method #{member}")
end
raise "a nested write destroyed the record" unless Todo.unscoped.exists?(nested.id) && !nested.destroyed?

# Untyped code computes with the values of columns, and a comparison never runs
# an action (haxe_ruby-jlqg.103).
values = StructureReads.untyped_values(nested)
expected_values = "nested|first owner|owned by renamed!|#{owner.id + 1}|true,true,true,true"
raise "untyped reads gave #{values}, expected #{expected_values}" unless owner.id == 1 && values == expected_values
raise "an untyped comparison took an action for a value" if StructureReads.compares_action(nested)
raise "an untyped comparison ran an action" unless Todo.unscoped.exists?(nested.id) && !nested.destroyed?

# Scopes with default and optional arguments (haxe_ruby-jlqg.36). Rails code and
# Haxe code can leave an argument out, and nil gets the default.
[["a", 1], ["a", 5], ["a|b", 1], ["a|b", 5], ["hidden", 5]].each { |title, stars| Note.create!(title: title, stars: stars) }
expected_sizes = [2, 2, 1, 4, 2, 2, 1, 2, 2]
raise "Haxe scope calls gave #{ScopeReads.sizes}, expected #{expected_sizes}" unless ScopeReads.sizes == expected_sizes
{
  "recent" => [Note.recent.map(&:stars), [5, 1]],
  "recent(nil)" => [Note.recent(nil).size, 2],
  "recent(1)" => [Note.recent(1).size, 1],
  "titled" => [Note.titled.count, 4],
  "marked" => [Note.marked("a").count, 2],
  "marked with nil" => [Note.marked("a", nil, 5).count, 1],
  "a chain" => [Note.titled("a").recent.map(&:title), ["a", "a"]],
  "the default scope" => [Note.count, 4]
}.each do |label, (actual, expected)|
  raise "scope #{label} gave #{actual.inspect}, expected #{expected.inspect}" unless actual == expected
end

# The ABI must not expose its Ruby implementation mixin as a Haxe superclass.
puts(Haxe::Ds::StringMap.superclass == Object && Haxe::Ds::IntMap.superclass == Object)
