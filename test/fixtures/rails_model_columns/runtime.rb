# Sends requests to the permit lists of the generated controller, and saves the
# result with real ActiveRecord on in-memory SQLite.
output_root = File.expand_path(ARGV.fetch(0))

require "active_record"
require "action_controller"
require "sqlite3"
require "active_support/time"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Migration.verbose = false

class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end

class ApplicationController < ActionController::Base
end

require Dir[File.join(output_root, "db/migrate/*_create_boards.rb")].fetch(0)
CreateBoards.new.migrate(:up)
require Dir[File.join(output_root, "db/migrate/*_create_tickets.rb")].fetch(0)
CreateTickets.new.migrate(:up)
Dir[File.join(output_root, "app/models/*.rb")].sort.each { |file| require file }
require File.join(output_root, "app/controllers/boards_controller")

def check(label, actual, expected)
  raise "#{label}: got #{actual.inspect}, expected #{expected.inspect}" unless actual == expected

  puts "ok #{label}"
end

def attributes(action, board)
  controller = BoardsController.new
  controller.params = ActionController::Parameters.new("board" => board, "ticket" => board)
  controller.public_send(action)
end

# Keys that no permit list names.
HOSTILE = {
  "id" => 99, "secrets" => { "admin" => true }, "created_at" => "2000-01-01", "board_id" => 1,
  "prefs_other" => { "a" => 1 }, "PREFS" => { "a" => 1 }, "prefs(1i)" => "2",
  "admin" => { "prefs" => { "a" => 1 } }, "permitted" => true
}.freeze
PREFS = { "theme" => "dark", "list" => [1, [2, 3]], "rows" => [{ "a" => { "b" => nil } }] }.freeze
STEPS = [{ "name" => "one", "more" => [{ "x" => 1 }] }, { "name" => "two" }].freeze

given = attributes(:short, HOSTILE.merge("title" => "T", "prefs" => PREFS, "steps" => STEPS, "card_ids" => []))
check("a JSON object and an array of objects arrive, and no other key", given.to_h, { "title" => "T", "card_ids" => [], "prefs" => PREFS, "steps" => STEPS })
check("the result is permitted", given.permitted?, true)

board = Board.create!(given).reload
check("Rails saves the whole JSON", [board.title, board.prefs, board.steps], ["T", PREFS, STEPS])
check("a hostile key changes nothing", [board.id, board.secrets, board.created_at.year == 2000], [1, nil, false])

check("a missing JSON key stays missing", attributes(:short, "title" => "T").to_h, { "title" => "T" })
check("plain values and null still arrive", attributes(:short, "prefs" => "text", "steps" => nil).to_h, { "prefs" => "text", "steps" => nil })
check("an object cannot replace a text column", attributes(:short, "title" => { "a" => 1 }, "prefs" => {}).to_h, { "prefs" => {} })
check("an array that is not JSON takes plain values only",
  [attributes(:short, "card_ids" => [1, 2]).to_h, attributes(:short, "card_ids" => [{ "id" => 1 }]).to_h, attributes(:short, "card_ids" => { "a" => 1 }).to_h],
  [{ "card_ids" => [1, 2] }, {}, {}])

nested = HOSTILE.merge("title" => "T", "prefs" => PREFS, "steps" => STEPS,
  "cards_attributes" => [{ "id" => 1, "data" => { "a" => [1, { "b" => 2 }] }, "board_id" => 7, "day" => "2026-01-01" }])
check("field refs take the JSON columns of each model", attributes(:field_refs, nested).to_h,
  { "title" => "T", "cards_attributes" => [{ "id" => 1, "data" => { "a" => [1, { "b" => 2 }] } }], "prefs" => PREFS })

rows = [{ "title" => "a", "dueOn" => "2026-01-01", "tags" => ["x"], "extra" => { "any" => [{ "b" => 1 }] }, "parts" => [{ "partName" => "p", "count" => 2 }] }, { "title" => "b" }]
card = ->(steps) { attributes(:field_refs, "cards_attributes" => [{ "steps" => steps }]).to_h["cards_attributes"].first }
check("an array of objects in a nested JSON column arrives", card.(rows), { "steps" => rows })
check("a key that the Haxe type does not have is dropped", card.([{ "title" => "a", "admin" => true }]), { "steps" => [{ "title" => "a" }] })
check("each other JSON value of the column arrives as before", [card.([1, "x"]), card.([]), card.({ "any" => 1 }), card.("text"), card.(nil)],
  [[1, "x"], [], { "any" => 1 }, "text", nil].map { |value| { "steps" => value } })

check("a JSON value from Haxe code keeps the names of its keys", attributes(:written, {}), [12, 12])

check("chosen keys stay the only keys", attributes(:chosen_keys, "prefs" => PREFS).to_h, { "prefs" => { "theme" => "dark" } })
CHOSEN_CARDS = [{ "data" => { "due_on" => "a", "dueOn" => "b" },
  "steps" => [{ "title" => "T", "dueOn" => "2026-12-25", "parts" => [{ "partName" => "P", "count" => 1 }] }] }]
check("chosen keys of a typed JSON value keep their Haxe names",
  attributes(:chosen_keys_of_several_words, "prefs" => { "fontSize" => 12, "theme" => "dark" }, "cards_attributes" => CHOSEN_CARDS).to_h,
  { "prefs" => { "fontSize" => 12 }, "cards_attributes" => [{ "data" => { "due_on" => "a" }, "steps" => [{ "dueOn" => "2026-12-25" }] }] })
check("chosen keys inside a list of a typed JSON value keep their Haxe names",
  attributes(:chosen_keys_of_parts, "cards_attributes" => CHOSEN_CARDS).to_h,
  { "cards_attributes" => [{ "steps" => [{ "parts" => [{ "partName" => "P" }] }] }] })
check("chosen keys have the name of the column in each spelling",
  attributes(:chosen_keys_in_ruby_spelling, "view_state" => PREFS).to_h, { "view_state" => { "theme" => "dark" } })
check("a list without JSON is the plain Rails call", attributes(:plain, HOSTILE.merge("title" => "T", "prefs" => PREFS)).to_h, { "title" => "T" })

# Each column of Ticket has the column type of the value that its Haxe type holds.
Time.zone = "UTC"
check("the migration gives each column a type of the database",
  Ticket.columns.to_h { |column| [column.name, column.type] },
  { "id" => :string, "state" => :string, "last_state" => :string, "urgency" => :integer, "email" => :string,
    "title" => :string, "views" => :integer, "weight" => :float, "closed_at" => :datetime, "due_on" => :date,
    "place" => :json, "labels" => :json, "notes" => :text, "price" => :decimal })
check("NULL follows the Haxe type", Ticket.columns.reject(&:null).map(&:name), %w[id state urgency email])
values = {
  "id" => "T-1", "state" => "closed", "last_state" => "open", "urgency" => 1, "email" => "ada@example.test", "title" => "Broken",
  "views" => 3, "weight" => 1.5, "closed_at" => Time.zone.local(2026, 1, 2, 3, 4, 5), "due_on" => Date.new(2026, 1, 3),
  "place" => { "city" => "Paris" }, "labels" => %w[a b], "notes" => "long", "price" => BigDecimal("10.25")
}
Ticket.create!(values)
check("Rails reads back each value", Ticket.find("T-1").attributes, values)
check("the defaults of the enums arrive", Ticket.create!(id: "T-2", email: "b@example.test").reload.slice(:state, :urgency), { "state" => "open", "urgency" => 2 })
check("a typed JSON column needs no dbType in a permit list",
  attributes(:ticket, "place" => { "city" => "Rome" }, "labels" => ["x"], "state" => { "a" => 1 }).to_h, { "place" => { "city" => "Rome" }, "labels" => ["x"] })

# An app can make each unpermitted key an error. The JSON column is not one.
ActionController::Parameters.action_on_unpermitted_parameters = :raise
check("the JSON column is not an unpermitted key", attributes(:short, "prefs" => PREFS).to_h, { "prefs" => PREFS })
begin
  attributes(:short, "prefs" => PREFS, "secrets" => PREFS)
  raise "an unpermitted key raised nothing"
rescue ActionController::UnpermittedParameters => error
  check("an unpermitted key still raises", error.params, ["secrets"])
end
