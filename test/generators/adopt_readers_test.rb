# frozen_string_literal: true

ENV["MT_NO_PLUGINS"] = "1"

require "minitest/autorun"
require "tmpdir"
require_relative "../../lib/hxruby/generators/adopt"

# The readers of `db/schema.rb` and of the Devise routes in `hxruby:adopt`.
class HXRubyAdoptReadersTest < Minitest::Test
  def test_text_in_a_line_is_not_an_option
    columns = columns(<<~RUBY)
      t.string "status", comment: "must set null: false and array: true later"
      t.string "label", default: "a, null: false"
      t.string "note", comment: "default: 5"
      t.string "code"
      t.index ["code"], name: "unique: true"
    RUBY
    assert_equal ["Null<String>", nil], columns["status"].values_at(:haxe_type, :default_haxe)
    assert_equal ["Null<String>", '"a, null: false"'], columns["label"].values_at(:haxe_type, :default_haxe)
    assert_nil columns["note"][:default_haxe]
    assert_equal [true, false], columns["code"].values_at(:index, :unique)
  end

  # Rails writes a decimal default as text, and a Float field takes a number.
  def test_number_defaults
    columns = columns(<<~RUBY)
      t.decimal "price", precision: 10, scale: 2, default: "0.0", null: false
      t.decimal "low", default: "-1.25"
      t.float "ratio", default: 1.5
      t.integer "count", default: -3
      t.string "text", default: "1.0"
      t.datetime "made_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    RUBY
    defaults = columns.transform_values { |column| column[:default_haxe] }
    assert_equal({ "price" => "0.0", "low" => "-1.25", "ratio" => "1.5", "count" => "-3", "text" => '"1.0"', "made_at" => nil }, defaults.except("id"))
    assert_equal ["Float", 10, 2], columns["price"].values_at(:haxe_type, :precision, :scale)
  end

  def test_an_index_with_a_condition_is_not_unique
    columns = columns(<<~RUBY)
      t.string "slug"
      t.string "email"
      t.index ["slug"], name: "by_slug", unique: true, where: "(deleted_at IS NULL)"
      t.index ["email"], name: "by_email_where: x", unique: true
    RUBY
    assert_equal [true, false], columns["slug"].values_at(:index, :unique)
    assert_equal [true, true], columns["email"].values_at(:index, :unique)
  end

  def test_only_a_plain_devise_route_can_move_to_haxe
    {
      "devise_for :users" => nil,
      "devise_for 'users'" => nil,
      "devise_for(\n  :users\n)" => nil,
      "if ENV['X']\n  get 'x'\nend\ndevise_for :users" => nil,
      "if ENV['X']\n  devise_for :users\nend" => "nested in another",
      "if ENV['X']\n  get 'x'\nend\nscope 'a' do\n  devise_for :users\nend" => "nested in another",
      "devise_for :users if ENV['X']" => "nested in another",
      "devise_for :users,\n  path: 'x'" => "unsupported options",
      "devise_for :users, :admins" => "unsupported options",
      "devise_for :users do\nend" => "uses a block",
    }.each do |line, reason|
      route = devise_routes("Rails.application.routes.draw do\n#{line}\nend\n").fetch(0)
      assert_equal ["users", reason.nil?], route.values_at(:resource, :route_authorable), line
      assert_includes route[:route_authorability_reason], reason.to_s, line
    end
    assert_includes devise_routes("devise_for :users\n").fetch(0)[:route_authorability_reason], "outside"
    assert_empty devise_routes("Rails.application.routes.draw do\n  devise_for name\nend\n")
  end

  private

  def columns(lines)
    Dir.mktmpdir("hxruby-schema.") do |root|
      path = File.join(root, "schema.rb")
      File.write(path, "ActiveRecord::Schema[8.1].define(version: 1) do\n  create_table \"orders\", force: :cascade do |t|\n#{lines.gsub(/^/, "    ")}  end\nend\n")
      inventory = HXRuby::Generators::Adopt.const_get(:SchemaParser).new(path, allow_dynamic: false).inventory
      inventory[:tables].first[:columns].to_h { |column| [column[:name], column] }
    end
  end

  def devise_routes(source)
    HXRuby::Generators::Adopt.allocate.send(:extract_devise_route_declarations, source, "config/routes.rb")
  end
end
