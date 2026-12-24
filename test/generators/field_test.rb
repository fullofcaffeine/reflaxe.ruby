# frozen_string_literal: true

ENV["MT_NO_PLUGINS"] = "1"

require "minitest/autorun"
require "tmpdir"
require_relative "../../lib/hxruby/generators/migration"
require_relative "../../lib/hxruby/generators/model"
require_relative "../../lib/hxruby/generators/scaffold"

# The `name:type` arguments of the generators. The generator smokes compile what
# is generated; this test owns the mapping and the refusals.
class HXRubyGeneratorFieldTest < Minitest::Test
  Field = HXRuby::Generators::Field
  Error = HXRuby::Generators::Error

  # spelling => [Haxe field type, migration column]
  COLUMNS = {
    "a" => ["Null<String>", "StringColumn({})"],
    "a:string" => ["Null<String>", "StringColumn({})"],
    "a:string!" => ["String", "StringColumn({nullable: false})"],
    "a:string{40}" => ["Null<String>", "StringColumn({limit: 40})"],
    "a:text" => ["Null<String>", "TextColumn({})"],
    "a:integer" => ["Null<Int>", "IntegerColumn({})"],
    "a:integer{2}!" => ["Int", "IntegerColumn({nullable: false, limit: 2})"],
    "a:bigint" => ["Null<Int>", "IntegerColumn({limit: 8})"],
    "a:float" => ["Null<Float>", "FloatColumn({})"],
    "a:decimal" => ["Null<Float>", "DecimalColumn({})"],
    "a:decimal{10,2}" => ["Null<Float>", "DecimalColumn({precision: 10, scale: 2})"],
    "a:decimal{10.2}" => ["Null<Float>", "DecimalColumn({precision: 10, scale: 2})"],
    "a:boolean" => ["Null<Bool>", "BooleanColumn({})"],
    "a:date" => ["Null<ruby.Date>", "DateColumn({})"],
    "a:datetime" => ["Null<rails.active_support.TimeWithZone>", "DateTimeColumn({})"],
    "a:time" => ["Null<rails.active_support.TimeWithZone>", "TimeColumn({})"],
    "a:json" => ["Null<TodoA>", "JsonColumn({})"],
    "a:String" => ["String", "StringColumn({nullable: false})"],
    "a:Null<String>" => ["Null<String>", "StringColumn({})"],
    "a:Int" => ["Int", "IntegerColumn({nullable: false})"],
    "a:Float" => ["Float", "FloatColumn({nullable: false})"],
    "a:Bool" => ["Bool", "BooleanColumn({nullable: false})"],
    "a:Date" => ["ruby.Date", "DateColumn({nullable: false})"],
  }.freeze

  # spelling => a part of the message
  REFUSED = {
    "a:strng" => "unknown type \"strng\". Did you mean string?",
    "a:STRING" => "Did you mean string?",
    "a:varchar" => "Did you mean string?",
    "a:Null<Strin>" => "unknown type \"Null<Strin>\"",
    "a:Array<Int>" => "unknown type",
    "a:attachment" => "@:hasOneAttached",
    "a:text{medium}" => "options that a RailsHx generator cannot write",
    "a:decimal102" => "Your shell expanded the braces",
    "a:string:unqiue" => "unknown option \"unqiue\"",
    "a:Null<String>!" => "accepts NULL and is required",
    "9a:string" => "Invalid field name",
    "class:string" => "Haxe keyword",
    "end:string" => "Ruby keyword",
  }.freeze

  def test_each_spelling_gives_one_haxe_type_and_one_column
    COLUMNS.each do |spelling, (haxe_type, column)|
      field = Field.parse(spelling)
      assert_equal haxe_type, field.field_type(field.haxe_type("Todo")), spelling
      assert_equal column, field.migration_column, spelling
    end
  end

  def test_an_index_of_the_rails_spelling
    assert_equal [true, false], Field.parse("a:index").then { |field| [field.index?, field.unique?] }
    assert_equal [true, true], Field.parse("a:string:uniq").then { |field| [field.index?, field.unique?] }
  end

  def test_references
    user = Field.parse("user:references!:uniq")
    assert_equal ["user_id"], user.columns
    assert_equal "{nullable: false, foreignKey: true, indexUnique: true}", user.migration_reference
    assert_equal "references", Field.parse("user:belongs_to").type

    subject = Field.parse("subject:references{polymorphic}!")
    assert_equal %w[subject_id subject_type], subject.columns
    assert_equal "{nullable: false, polymorphic: true}", subject.migration_reference
    lines = subject.model_lines("Todo")
    assert_includes lines, "public var subjectId:Int;"
    assert_includes lines, "public var subjectType:String;"
    assert_includes lines, "@:belongsTo({polymorphic: true, foreignKey: \"subjectId\", optional: false})"
  end

  def test_a_list_keeps_the_comma_of_a_type
    assert_equal ["title:string", "price:decimal{10,2}", "meta:Map<String,Int>"],
      Field.split_list("title:string, price:decimal{10,2},meta:Map<String,Int>")
  end

  def test_a_refused_field_says_what_to_write
    REFUSED.each do |spelling, message|
      error = assert_raises(Error, spelling) { Field.parse(spelling) }
      assert_includes error.message, message
    end
    unknown = assert_raises(Error) { Field.parse("a:strng") }.message
    (Field::TYPES.keys + ["belongs_to"]).each { |type| assert_includes unknown, type }
  end

  # The generators stop before the first file, also when only the last field is wrong.
  def test_a_refused_field_writes_no_file
    ["done:strng", "title:text", "userId:string"].each do |wrong|
      fields = ["title:string", "user:references", wrong]
      assert_no_files(wrong) { |dir| HXRuby::Generators::Model.run(["Todo", *fields, "--output", dir]) }
      assert_no_files(wrong) { |dir| HXRuby::Generators::Migration.run(["CreateTodos", *fields, "--output", dir]) }
      assert_no_files(wrong) { |dir| HXRuby::Generators::Scaffold.run(["--model", "Todo", "--fields", fields.join(","), "--controller", "--output", dir]) }
    end
    assert_no_files("save:string") { |dir| HXRuby::Generators::Model.run(["Todo", "save:string", "--output", dir]) }
    assert_no_files("id:integer") { |dir| HXRuby::Generators::Scaffold.run(["--model", "Todo", "--fields", "id:integer", "--output", dir]) }
  end

  private

  def assert_no_files(label)
    Dir.mktmpdir("hxruby-field.") do |dir|
      assert_raises(Error, label) { capture_io { yield dir } }
      assert_empty Dir.glob("**/*", File::FNM_DOTMATCH, base: dir).reject { |path| path == "." }, label
    end
  end
end
