# frozen_string_literal: true

ENV["MT_NO_PLUGINS"] = "1"

require "json"
require "minitest/autorun"
require "pathname"
require_relative "../../runtime/hxruby/core"
require_relative "../../runtime/hxruby/data_define"
require_relative "../../runtime/hxruby/hx_exception"

module Int; end unless defined?(Int)
module Float_; end unless defined?(Float_)
module Bool; end unless defined?(Bool)
module Dynamic; end unless defined?(Dynamic)
module TestEnumForTypeCheck
  def self.__hx_constructs
    [{ name: "Happy", index: 0, method: :happy, arity: 0 }]
  end

  Happy = Data.define(:__hx_tag, :__hx_index)
end

class TestClassForTypeCheck; end

class TestTypeFieldBase
  def self.__hx_fields
    { instance: %w[baseMethod baseValue], static: %w[baseStatic] }
  end
end

class TestTypeFieldChild < TestTypeFieldBase
  def self.__hx_fields
    { instance: %w[childValue], static: [] }
  end
end

class TestJsonFieldBase
  attr_accessor :parent_value

  def self.__hx_name
    "TestJsonFieldBase"
  end

  def self.__hx_fields
    { instance: %w[ignored parentValue], static: [] }
  end

  def initialize
    @parent_value = 1
  end

  def ignored
    "method"
  end
end

class TestJsonFieldChild < TestJsonFieldBase
  attr_accessor :child_value

  def self.__hx_name
    "TestJsonFieldChild"
  end

  def self.__hx_fields
    { instance: %w[childValue], static: [] }
  end

  def initialize
    super
    @child_value = "ruby"
  end
end

module TestInterfaceForTypeCheck; end

class TestInterfaceImplementor
  include TestInterfaceForTypeCheck
end

class TestClassWithToString
  def to_string
    "TestClassWithToString.toString()"
  end
end

# A compiled Haxe class and enum carry their Haxe name; the text of the type and
# of an instance without `toString` uses it.
class TestHaxeNamedType
  def self.__hx_name
    "pkg.Named"
  end
end

module TestHaxeNamedEnum
  def self.__hx_name
    "pkg.Mood"
  end

  def self.__hx_constructs
    []
  end
end

# Compiled Haxe classes that extend a Ruby class or include a Ruby module that
# defines `to_s`, and one that declares `to_s` itself through
# `@:native("to_s")` on its `toString`.
class TestHaxePath < Pathname
  def self.__hx_name
    "pkg.HaxePath"
  end
end

class TestHaxeError < StandardError
  def self.__hx_name
    "pkg.HaxeError"
  end
end

module TestRubyLabel
  def to_s
    "label"
  end
end

class TestHaxeLabeled
  include TestRubyLabel

  def self.__hx_name
    "pkg.Labeled"
  end
end

class TestHaxeNativeNamedToS
  def self.__hx_name
    "pkg.NativeNamed"
  end

  def to_s
    "renamed"
  end
end

class TestReflectBox
  attr_accessor :label
  attr_accessor :camel_value

  def self.__hx_name
    "TestReflectBox"
  end

  def initialize(label)
    @label = label
    @camel_value = "camel"
  end

  def get_label
    "get:#{label}"
  end

  def set_label(value)
    self.label = "set:#{value}"
  end

  def describe(prefix)
    "#{prefix}:#{label}"
  end

  def ping
    "pong:#{label}"
  end
end

# A compiled class with field metadata: two variables (one never assigned, one
# renamed) and two methods. Reflect.fields lists only the variables.
class TestReflectFieldList
  attr_accessor :camel_value
  attr_accessor :hash_
  attr_accessor :unset

  def self.__hx_name
    "TestReflectFieldList"
  end

  def self.__hx_fields
    {instance: ["camelValue", "describe", "hash", "toString", "unset"], static: []}
  end

  def self.__hx_ruby_names
    {instance: {"hash" => "hash_"}, static: {}}
  end

  def initialize
    @camel_value = 1
    @hash_ = 2
  end

  def describe
    "d"
  end

  def to_string
    "s"
  end
end

# A compiled class with inline variables, which have no Ruby member. `name` is
# also a method of every Ruby class.
class TestReflectInlineConstants
  def self.__hx_name
    "TestReflectInlineConstants"
  end

  def self.__hx_fields
    {instance: [], static: ["limit", "name", "owner", "plain"], inline: {"limit" => 3, "name" => nil, "owner" => -> { TestReflectFieldList }}}
  end

  def self.plain
    1
  end
end

# The shape the compiler emits for members it renamed: Haxe `hash` and `send`
# are Ruby `hash_` and `send_`, `_x` keeps its underscore next to `x`, and the
# static `name` is `name_`. `call` is an ordinary method, not a function value.
class TestReflectRenamed
  attr_accessor :hash_
  attr_accessor :_x
  attr_accessor :x

  def self.__hx_name
    "TestReflectRenamed"
  end

  def self.__hx_ruby_names
    {instance: {"_x" => "_x", "hash" => "hash_", "send" => "send_"}, static: {"name" => "name_"}}
  end

  def self.name_
    "static name"
  end

  def initialize
    @hash_ = 7
    @_x = 1
    @x = 2
  end

  def send_(value)
    "send:#{value}"
  end

  def call
    "called"
  end
end

# A Ruby object behind a Haxe structure type: stored and computed readers, an
# accessor without a value, a reader that needs an argument, and an action.
class TestRubyRecord
  attr_accessor :unset
  attr_reader :destroyed

  def label = "computed"

  def broken = missing_helper

  def scale(factor) = factor * 2

  def scale=(value); end

  def destroy
    @destroyed = true
  end
end

# A Ruby object with snake-case members, the way Ruby and Rails name them.
class TestSnakeRecord
  attr_accessor :user_id
  attr_reader :read_only, :unset_reader, :deleted

  def initialize
    @user_id = 1
    @read_only = "set in Ruby"
  end

  def full_name = "Ada Lovelace"

  def greet_with(word) = "#{word} Ada"

  def delete_all
    @deleted = true
  end

  # `Reflect.getProperty` must not find this accessor by the name `userId`.
  def get_user_id = raise("a reflective read ran a method")

  private

  attr_writer :secret_code
end

class TestReflectStatics
  def self.answer
    42
  end
end

class HXRubyRuntimeTest < Minitest::Test
  def test_dynamic_add_follows_haxe_untyped_plus
    assert_equal "s1", HXRuby.dynamic_add("s", 1)
    assert_equal "1s", HXRuby.dynamic_add(1, "s")
    assert_equal "snull", HXRuby.dynamic_add("s", nil)
    assert_equal "nulls", HXRuby.dynamic_add(nil, "s")
    assert_equal "ab", HXRuby.dynamic_add("a", "b")
    assert_equal 3, HXRuby.dynamic_add(1, 2)
    assert_equal 1.5, HXRuby.dynamic_add(1, 0.5)
  end

  def test_dynamic_compare_orders_as_haxe_does
    assert_equal(-1, HXRuby.dynamic_compare(1, 1.5))
    assert_equal 1, HXRuby.dynamic_compare("b", "a")
    assert_equal(-1, HXRuby.dynamic_compare(false, true))
    assert_equal 1, HXRuby.dynamic_compare(true, false)
    # A Ruby object keeps its own order.
    assert_equal(-1, HXRuby.dynamic_compare(Time.at(1), Time.at(2)))
    [nil, true, [1], { "a" => 1 }, Object.new].each { |value| assert_equal 0, HXRuby.dynamic_compare(value, value) }
    [[nil, 1], [1, nil], ["10", 5], [5, "10"], [true, 1], [nil, false], [[1], [2]], [[1], [1]], [{}, {}],
     [Float::NAN, 1], [Object.new, 1]].each do |left, right|
      assert_predicate HXRuby.dynamic_compare(left, right), :nan?, "#{left.inspect} and #{right.inspect} have no order"
    end
  end

  def test_int_key_gives_a_whole_float_its_integer
    assert_same 1, HXRuby.int_key(1.0)
    assert_same 0, HXRuby.int_key(-0.0)
    assert_equal 1.5, HXRuby.int_key(1.5)
    assert_equal Float::INFINITY, HXRuby.int_key(Float::INFINITY)
    assert_predicate HXRuby.int_key(Float::NAN), :nan?
  end

  # The maps of grouped ActiveRecord counts, in a process of their own: they
  # define the Haxe module.
  def test_runtime_int_map_finds_a_whole_float_key
    code = <<~RUBY
      map = Haxe::Ds::IntMap.new
      map.set(1.0, "a")
      map.set(2, "b")
      print [map.get(1), map.get(2.0), map.exists(2.0), map.remove(1.0), map.exists(1), map.get(nil)].inspect
    RUBY
    runtime = File.expand_path("../../runtime/hxruby", __dir__)
    output = IO.popen([RbConfig.ruby, "-r", "#{runtime}/core", "-r", "#{runtime}/maps", "-e", code], &:read)
    assert_equal '["a", "b", true, true, false, nil]', output
  end

  def test_dynamic_equal_compares_reference_values_by_identity
    list = [1]
    structure = { "v" => 1 }
    tagged = Data.define(:value, :__hx_tag, :__hx_index)
    with_argument = tagged.new(1, "Tagged", 1)
    assert HXRuby.dynamic_equal?(list, list)
    refute HXRuby.dynamic_equal?(list, [1])
    assert HXRuby.dynamic_equal?(structure, structure)
    refute HXRuby.dynamic_equal?(structure, { "v" => 1 })
    assert HXRuby.dynamic_equal?(with_argument, with_argument)
    refute HXRuby.dynamic_equal?(with_argument, tagged.new(1, "Tagged", 1))
  end

  def test_dynamic_equal_compares_values_with_ruby_equality
    happy = TestEnumForTypeCheck::Happy
    assert HXRuby.dynamic_equal?("ab", +"ab")
    assert HXRuby.dynamic_equal?(1, 1.0)
    assert HXRuby.dynamic_equal?(nil, nil)
    refute HXRuby.dynamic_equal?(nil, [])
    refute HXRuby.dynamic_equal?(Float::NAN, Float::NAN)
    assert HXRuby.dynamic_equal?(happy.new("Happy", 0), happy.new("Happy", 0))
  end

  def test_array_search_uses_haxe_equality
    first = [1]
    second = [1]
    assert_equal(-1, HXRuby.array_index_of([first], second))
    assert_equal 1, HXRuby.array_index_of([second, first], first)
    assert_equal 0, HXRuby.array_last_index_of([first, second], first)
    assert_equal 1, HXRuby.array_index_of(%w[a b], +"b")
    assert_equal(-1, HXRuby.array_index_of([Float::NAN], Float::NAN))
    items = [first, second]
    refute HXRuby.array_remove(items, [1])
    assert HXRuby.array_remove(items, second)
    assert_equal 1, items.length
    # The compiler passes the comparison when the static types prove it.
    assert_equal(-1, HXRuby.array_index_of(["a"], +"a", nil, true))
    assert_equal 0, HXRuby.array_index_of([first], second, nil, false)
  end

  def test_stringify_matches_haxe_basics
    assert_equal "null", HXRuby.stringify(nil)
    assert_equal "true", HXRuby.stringify(true)
    assert_equal "false", HXRuby.stringify(false)
    assert_equal "[1,2]", HXRuby.stringify([1, 2])
    assert_equal "TestClassWithToString.toString()", HXRuby.stringify(TestClassWithToString.new)
    assert_equal "Happy", HXRuby.stringify(TestEnumForTypeCheck::Happy.new("Happy", 0))
  end

  # The expected text is the output of `haxe --interp` (docs/profiles.md,
  # "Text Of Values").
  def test_stringify_float_text_matches_the_haxe_interpreter
    {
      1.0 => "1", -0.0 => "-0", 2.5 => "2.5", 100.0 => "100",
      1e21 => "1e+21", 1e20 => "1e+20", 1e15 => "1e+15", 1e-7 => "1e-07", 0.0001 => "0.0001",
      123456789012345680.0 => "123456789012345680", 123456789000.0 => "123456789000",
      0.1 + 0.2 => "0.300000000000000044", 1.0 / 3 => "0.333333333333333315",
      5e-324 => "4.94065645841e-324", 1.7976931348623157e308 => "1.79769313486231571e+308",
      Float::INFINITY => "infinity", -Float::INFINITY => "neg_infinity"
    }.each do |value, text|
      assert_equal text, HXRuby.stringify(value)
      assert_equal value, HXRuby.parse_float(text) if value.finite?
    end
    assert_equal "nan", HXRuby.stringify(Float::NAN)
    assert_equal "[1,2.5,null]", HXRuby.stringify([1.0, 2.5, nil])
    assert_equal "7", HXRuby.stringify(7)
  end

  def test_stringify_structure_map_type_and_function_text
    assert_equal "{a: 1, b: x, c: null}", HXRuby.stringify({ "a" => 1.0, "b" => "x", "c" => nil })
    assert_equal "{}", HXRuby.stringify({})
    assert_equal "[{o: {n: 2.5}}]", HXRuby.stringify([{ "o" => { "n" => 2.5 } }])
    assert_equal "custom", HXRuby.stringify({ "toString" => -> { "custom" } })
    assert_equal "{toString: text}", HXRuby.stringify({ "toString" => "text" })
    # A Ruby-owned Hash keeps its default block unused.
    assert_equal "{}", HXRuby.stringify(Hash.new { |_hash, key| raise "default block ran for #{key}" })
    assert_equal "[a => 1, 2 => [x]]", HXRuby.map_string({ "a" => 1.0, 2 => ["x"] })
    assert_equal "[]", HXRuby.map_string({})
    assert_equal "#fun", HXRuby.stringify(-> {})
    assert_equal "#fun", HXRuby.stringify(method(:puts))
    assert_equal "Class<String>", HXRuby.stringify(String)
    assert_equal "Class<Array>", HXRuby.stringify(Array)
    assert_equal "Class<pkg.Named>", HXRuby.stringify(TestHaxeNamedType)
    assert_equal "Enum<pkg.Mood>", HXRuby.stringify(TestHaxeNamedEnum)
    # A Haxe object without toString prints the Haxe name of its class.
    assert_equal "pkg.Named", HXRuby.stringify(TestHaxeNamedType.new)
    # A Ruby class and a Ruby object without a Haxe name keep their Ruby text.
    assert_equal "Comparable", HXRuby.stringify(Comparable)
    assert_equal "sym", HXRuby.stringify(:sym)
  end

  # The Haxe name replaces only Ruby's default object text. A `to_s` from a Ruby
  # superclass or mixin of a Haxe class is Ruby-owned text and stays; a `to_s`
  # that the Haxe class declares (`@:native("to_s")`) is not a `toString`.
  def test_stringify_keeps_the_to_s_of_a_ruby_ancestor
    assert_equal "a/b", HXRuby.stringify(Pathname.new("a/b"))
    assert_equal "a/b", HXRuby.stringify(TestHaxePath.new("a/b"))
    assert_equal "[a/b]", HXRuby.stringify([TestHaxePath.new("a/b")])
    assert_equal "failed", HXRuby.stringify(TestHaxeError.new("failed"))
    assert_equal "label", HXRuby.stringify(TestHaxeLabeled.new)
    assert_equal "pkg.NativeNamed", HXRuby.stringify(TestHaxeNativeNamedToS.new)
    assert_match(/\A#<Object:0x\h+>\z/, HXRuby.stringify(Object.new))
  end

  def test_json_prepare_writes_haxe_float_text
    require "json"
    assert_equal "[1,2.5,1e+21,-0,null,3]", JSON.generate(HXRuby.json_prepare([1.0, 2.5, 1e21, -0.0, Float::NAN, 3]))
    assert_equal "{\n  \"a\": 1\n}", JSON.pretty_generate(HXRuby.json_prepare({ "a" => 1.0 }), indent: "  ")
  end

  def test_number_and_string_helpers
    assert_equal 42, HXRuby.parse_int("42")
    assert_equal 100, HXRuby.parse_int("100x123")
    assert_equal 23, HXRuby.parse_int("23e2")
    assert_equal 16, HXRuby.parse_int("0x10z")
    assert_equal(-160, HXRuby.parse_int("-0xa0"))
    assert_equal 0, HXRuby.parse_int("0b10")
    assert_nil HXRuby.parse_int("nope")
    assert_nil HXRuby.parse_int("0x")
    assert_nil HXRuby.parse_int("-0X")
    assert_nil HXRuby.parse_int("0xg")
    assert_equal 0, HXRuby.parse_int("0")
    assert_in_delta 3.5, HXRuby.parse_float("3.5"), 0.0001
    assert_in_delta 100.0, HXRuby.parse_float("100x123"), 0.0001
    assert_in_delta 5.3, HXRuby.parse_float("5.3 1"), 0.0001
    assert_in_delta 6.0, HXRuby.parse_float("6e"), 0.0001
    assert HXRuby.parse_float("nope").nan?
    assert_equal "ab", HXRuby.string_substr("abcd", 0, 2)
    assert_equal "abc", HXRuby.string_substr("abcd", 0, -1)
    assert_equal "", HXRuby.string_substr("abcd", 0, -9)
    assert_equal "B", HXRuby.string_char_at("ABC", 1)
    assert_equal "", HXRuby.string_char_at("ABC", -1)
    assert_equal "", HXRuby.string_char_at("ABC", 99)
    assert_equal 66, HXRuby.string_char_code_at("ABC", 1)
    # A position is one code point, also outside the Basic Multilingual Plane.
    assert_equal 0x1F600, HXRuby.string_char_code_at("😀", 0)
    assert_nil HXRuby.string_char_code_at("😀", 1)
    assert_equal 98, HXRuby.string_char_code_at("a😀b", 2)
    assert_equal "b", HXRuby.string_substr("a😀b", 2)
    assert_equal "😀", HXRuby.string_substr("a😀b", -2, 1)
    assert_nil HXRuby.string_char_code_at("ABC", 99)
    assert_equal 3, HXRuby.string_index_of("abcabc", "a", 1)
    assert_equal 3, HXRuby.string_index_of("abc", "", 3)
    assert_equal -1, HXRuby.string_index_of("abc", "z")
    assert_equal 2, HXRuby.string_index_of("a😀b", "b")
    # A negative start counts from the end, as on the Haxe interpreter.
    assert_equal 5, HXRuby.string_index_of("abcabc", "c", -1)
    assert_equal(-1, HXRuby.string_index_of("abcabc", "a", -1))
    assert_equal 0, HXRuby.string_index_of("abcabc", "a", -100)
    assert_equal 0, HXRuby.string_index_of("abcabc", "", -1)
    assert_equal 6, HXRuby.string_index_of("abcabc", "", 10)
    assert_equal 3, HXRuby.string_last_index_of("abcabc", "a")
    assert_equal 0, HXRuby.string_last_index_of("abcabc", "a", 2)
    assert_equal -1, HXRuby.string_last_index_of("abc", "z")
    assert_equal 2, HXRuby.string_last_index_of("a😀b", "b")
    assert_equal(-1, HXRuby.string_last_index_of("abcabc", "a", -1))
    assert_equal 0, HXRuby.string_last_index_of("abcabc", "", -1)
    assert_equal 6, HXRuby.string_last_index_of("abcabc", "", 10)
    assert_equal ["a", "b", ""], HXRuby.string_split("a,b,", ",")
    assert_equal ["a", "b"], HXRuby.string_split("ab", "")
    # Ruby's split(" ") is a whitespace mode; Haxe splits on each single space.
    assert_equal ["a", "b", "", "c"], HXRuby.string_split("a b  c", " ")
    assert_equal ["", "a", ""], HXRuby.string_split(" a ", " ")
    assert_equal ["a\tb", "c"], HXRuby.string_split("a\tb c", " ")
    assert_equal ["a", "b"], HXRuby.string_split("a  b", "  ")
    # Ruby returns [] for an empty receiver; Haxe returns one empty field.
    assert_equal [""], HXRuby.string_split("", ",")
    assert_equal [], HXRuby.string_split("", "")
    assert_equal "bc", HXRuby.string_substring("abcd", 1, 3)
    assert_equal "bc", HXRuby.string_substring("abcd", 3, 1)
    assert_equal "ab", HXRuby.string_substring("abcd", -2, 2)
    assert_equal(-1, HXRuby.string_compare("a", "b"))
    assert_equal 1, HXRuby.string_compare("𠜎zя", "abя")
    # Code point order: U+FF61 sorts before U+10002. UTF-16 order is the reverse.
    assert_equal(-1, HXRuby.string_compare("\uFF61", "\u{10002}"))
    assert_equal 0, HXRuby.string_compare("я", "я")
  end

  # A null receiver fails, as on the interpreter, also where a helper answers
  # a negative position or an empty search text without reading the text.
  def test_string_helpers_raise_for_a_null_receiver
    [
      -> { HXRuby.string_char_at(nil, 0) },
      -> { HXRuby.string_char_at(nil, -1) },
      -> { HXRuby.string_char_code_at(nil, -1) },
      -> { HXRuby.string_index_of(nil, "", -1) },
      -> { HXRuby.string_last_index_of(nil, "", -1) },
      -> { HXRuby.string_split(nil, "") },
      -> { HXRuby.string_substr(nil, 0) },
      -> { HXRuby.string_substring(nil, 0, 1) },
      -> { HXRuby.string_tools_is_space(nil, 0) },
      -> { HXRuby.string_tools_fast_code_at(nil, 0) },
      -> { HXRuby.string_tools_lpad(nil, "*", 0) },
      -> { HXRuby.string_tools_lpad("ab", nil, 0) },
      -> { HXRuby.string_tools_rpad("ab", nil, 0) }
    ].each { |call| assert_raises(NoMethodError) { call.call } }
  end

  # As the Haxe code of StringTools: an empty pad gives the text back, also
  # nil, and rpad adds a nil text to a StringBuf as "null".
  def test_string_pad_helpers_follow_haxe_for_a_null_text
    assert_nil HXRuby.string_tools_lpad(nil, "", 6)
    assert_nil HXRuby.string_tools_rpad(nil, "", 6)
    assert_equal "null**", HXRuby.string_tools_rpad(nil, "*", 6)
    assert_equal "null", HXRuby.string_tools_rpad(nil, "*", 0)
    assert_equal "123**", HXRuby.string_tools_rpad(123, "*", 5)
  end

  # The interpreter finds null and any other value unordered: each ordered
  # operator is false, which NaN gives at the `string_compare(a, b) < 0` site.
  def test_string_compare_with_nil_is_unordered
    [[nil, "a"], ["a", nil], [nil, ""], ["", nil]].each do |left, right|
      compared = HXRuby.string_compare(left, right)
      refute compared < 0
      refute compared <= 0
      refute compared > 0
      refute compared >= 0
    end
    assert_equal 0, HXRuby.string_compare(nil, nil)
    assert_equal(-1, HXRuby.string_compare(:a, "b"))
    assert_equal 1, HXRuby.string_compare(123, 9)
  end

  def test_string_tools_helpers
    assert HXRuby.string_tools_is_space(" a", 0)
    refute HXRuby.string_tools_is_space(" a", 1)
    assert_equal "--hi", HXRuby.string_tools_lpad("hi", "-", 4)
    assert_equal "hi--", HXRuby.string_tools_rpad("hi", "-", 4)
    assert_equal "hi", HXRuby.string_tools_lpad("hi", "", 4)
    assert_equal 0x1F600, HXRuby.string_tools_fast_code_at("😀", 0)
    assert_equal 0, HXRuby.string_tools_fast_code_at("😀", 1)
    assert_equal "-a😀b", HXRuby.string_tools_lpad("a😀b", "-", 4)
    assert_equal "a😀b-", HXRuby.string_tools_rpad("a😀b", "-", 4)
    assert HXRuby.string_tools_is_space("😀 ", 1)
    assert_equal 0, HXRuby.string_tools_fast_code_at("A", 99)
    assert HXRuby.string_tools_is_eof(nil)
    assert HXRuby.string_tools_is_eof(0)
    refute HXRuby.string_tools_is_eof(65)
  end

  def test_native_iterator_and_key_value_entries
    iterator = HXRuby.native_iterator([10, 20])

    assert iterator.has_next
    assert_equal 10, iterator.next_
    assert iterator.has_next
    assert_equal 20, iterator.next_
    refute iterator.has_next

    # `StringTools.keyValueIterator(s)` compiles to this call: one entry for
    # each code point.
    entries = HXRuby.key_value_iterator("zя𠜎".codepoints)
    pairs = []
    while entries.has_next
      entry = entries.next_
      pairs << [entry.key, entry.value]
    end
    assert_equal [[0, 122], [1, 1103], [2, 0x2070E]], pairs
  end

  # Haxe inlines `hasNext` and `next` of haxe.iterators.ArrayKeyValueIterator
  # into a loop over a value of that type, so the loop reads `current` and
  # `array`. The iterator reads the array as the loop runs.
  def test_array_key_value_iterator_has_the_inlined_fields
    array = [5, 6]
    iterator = HXRuby.key_value_iterator(array)
    assert_equal 0, iterator.current
    assert_same array, iterator.array
    keys = []
    while iterator.current < iterator.array.length
      keys << iterator.current
      array.push(7) if iterator.current.zero?
      iterator.current += 1
    end
    assert_equal [0, 1, 2], keys

    live = HXRuby.key_value_iterator(array = [1])
    entry = live.next_
    array.push(2)
    assert_equal [0, 1], [entry.key, entry.value]
    assert live.has_next
    assert_equal 2, live.next_.value
    refute live.has_next
    assert_equal "haxe.iterators.ArrayKeyValueIterator", HXRuby.stringify(live)
    assert_equal true, HXRuby.reflect_field(HXRuby.key_value_iterator([1]), "hasNext").call
    assert_raises(NoMethodError) { HXRuby.key_value_iterator(nil) }
  end

  def test_iterator_prefers_haxe_iterator_and_wraps_native_arrays
    native = HXRuby.iterator([7])
    assert native.has_next
    assert_equal 7, native.next_
    refute native.has_next

    haxe_like = Struct.new(:iterator).new(:kept)
    assert_equal :kept, HXRuby.iterator(haxe_like)
  end

  def test_json_prepare_preserves_haxe_generation_semantics
    assert_nil HXRuby.json_prepare(Float::INFINITY)
    assert_nil HXRuby.json_prepare(-Float::INFINITY)
    assert_nil HXRuby.json_prepare(Float::NAN)

    keys = []
    replacer = lambda do |key, value|
      keys << key.to_s
      value.is_a?(Integer) ? value * 2 : value
    end
    prepared = HXRuby.json_prepare({ "count" => 2, "values" => [3] }, replacer)
    assert_equal({ "count" => 4, "values" => [6] }, prepared)
    assert_includes keys, ""
    assert_includes keys, "count"
    assert_includes keys, "0"

    assert_equal({ "childValue" => "ruby", "parentValue" => 1 }, HXRuby.json_prepare(TestJsonFieldChild.new))
  end

  def test_json_reject_lax_syntax_scans_only_for_json_gems_older_than_2_20
    with_json_lax_parser(nil) do
      assert_nil HXRuby.json_reject_lax_syntax("[1]")
      assert_equal Gem::Version.new(JSON::VERSION) < Gem::Version.new("2.20"), HXRuby.instance_variable_get(:@json_lax_parser)
    end
    # json 2.20 and later reject this syntax in JSON.parse itself.
    with_json_lax_parser(false) do
      assert_nil HXRuby.json_reject_lax_syntax('{/*c*/"a":1}')
      assert_nil HXRuby.json_reject_lax_syntax('["\\x"]')
    end
  end

  def test_json_reject_lax_syntax_rejects_comments_and_unknown_escapes
    with_json_lax_parser(true) do
      {
        '{/*c*/"a":1}' => "unexpected comment at byte 1",
        "{\"a\":1 // c\n}" => "unexpected comment at byte 7",
        "/*c*/[1]" => "unexpected comment at byte 0",
        '{/* " */"a":1}' => "unexpected comment at byte 1",
        '["é"]/**/' => "unexpected comment at byte 6",
        '["\\x"]' => "unexpected escape at byte 2",
        '{"k\\x":1}' => "unexpected escape at byte 3",
        '["\\\\\\x"]' => "unexpected escape at byte 4"
      }.each do |text, message|
        error = assert_raises(JSON::ParserError, text) { HXRuby.json_reject_lax_syntax(text) }
        assert_equal message, error.message
      end
      assert_raises(JSON::ParserError) { HXRuby.json_reject_lax_syntax("[1]/**/".encode(Encoding::UTF_16LE)) }
    end
  end

  def test_json_replace_lone_surrogates_changes_only_halves_that_stand_alone
    {
      '"\\ud83d"' => '"\\ufffd"',
      '"\\uDC00x"' => '"\\ufffdx"',
      '"\\ud83d\\u0041"' => '"\\ufffd\\u0041"',
      '"\\ude00\\ud83d"' => '"\\ufffd\\ufffd"',
      '"\\ud800\\ud83d\\ude00"' => '"\\ufffd\\ud83d\\ude00"',
      '"\\ud83d\\ude00\\ude00"' => '"\\ud83d\\ude00\\ufffd"',
      '"\\\\\\ud800"' => '"\\\\\\ufffd"',
      '"\\\\ud800"' => '"\\\\ud800"',
      '"\\\\ud83d\\ude00"' => '"\\\\ud83d\\ufffd"',
      '"\\\\\\\\uD800\\uDC00"' => '"\\\\\\\\uD800\\ufffd"',
      '{"é\\ud800":1}' => '{"é\\ufffd":1}'
    }.each do |text, expected|
      result = HXRuby.json_replace_lone_surrogates(text)
      assert_equal expected, result
      assert_equal Encoding::UTF_8, result.encoding
      assert_equal expected, HXRuby.json_replace_lone_surrogates(text.encode(Encoding::UTF_16LE))
    end
    ['"\\ud83d\\ude00"', '"\\ud83d\\ude00"'.b, '"\\u00e9"', "\"\xFF\""].each do |text|
      assert_same text, HXRuby.json_replace_lone_surrogates(text)
    end
    assert_nil HXRuby.json_replace_lone_surrogates(nil)
    # json raises for text that Haxe rejects too.
    assert_raises(JSON::ParserError) { JSON.parse(HXRuby.json_replace_lone_surrogates('\\ud800')) }
  end

  def test_json_reject_lax_syntax_accepts_slashes_and_escapes_inside_strings
    with_json_lax_parser(true) do
      [
        '{"u":"http://x/*y*/","p":"a//b"}',
        '["\\/\\\\\\b\\f\\n\\r\\t\\"\\u00e9"]',
        '["C:\\\\Users"]',
        '["a/b"]'.encode(Encoding::UTF_16LE),
        '["a/b"]'.encode(Encoding::ISO_8859_1),
        "[\"\xFF/\"]".b,
        "[\"\xFF/\"]".dup.force_encoding(Encoding::UTF_8)
      ].each do |text|
        assert_nil HXRuby.json_reject_lax_syntax(text), text.inspect
      end
    end
  end

  def test_data_define_compatibility_and_enum_metadata
    option = Data.define(:value, :__hx_tag, :__hx_index)
    some = option.new(41, "Some", 1)

    assert_equal [41, "Some", 1], some.deconstruct
    assert_equal({ value: 41, __hx_tag: "Some" }, some.deconstruct_keys([:value, :__hx_tag]))
    assert_equal "Some", HXRuby.enum_tag(some)
    assert_equal 1, HXRuby.enum_index(some)
  end

  def test_hx_exception_carries_any_haxe_value
    error = assert_raises(HxException) { raise HxException.wrap({ "message" => "boom" }) }

    assert_instance_of HxValueException, error
    assert_equal({ "message" => "boom" }, error.value)
    assert_equal({ "message" => "boom" }, error.unwrap)
    assert_equal({ "message" => "boom" }, error.native)
    assert_equal "{message: boom}", error.message
    assert_equal error.message, error.get_message
    assert_same error, HxException.wrap(error)
    assert_same error, HxException.thrown(error)
    assert_same error, HxException.caught(error)
  end

  def test_hx_exception_is_the_haxe_exception_base_class
    inner = HxException.new("inner")
    outer = HxException.new("outer", inner)

    assert_kind_of StandardError, inner
    assert_equal "inner", inner.message
    assert_equal "inner", inner.get_message
    assert_equal "inner", inner.to_string
    assert_equal "inner", HXRuby.stringify(inner)
    assert_nil inner.previous
    assert_nil inner.get_previous
    assert_same inner, inner.native
    assert_same inner, inner.get_native
    assert_same inner, inner.unwrap
    assert_equal [], inner.get_stack
    assert_same inner, outer.previous
    assert_same inner, outer.get_previous
    assert_same inner, HxException.wrap(inner)
    assert_same inner, HxException.caught(inner)
    assert_equal "Exception: inner", inner.details
    assert_equal "Exception: inner\n\nNext Exception: outer", outer.details
    assert_equal "native value", HxException.new("with native", nil, "native value").native
  end

  def test_hx_exception_subclasses_are_ordinary_ruby_errors
    subclass = Class.new(HxException) do
      attr_reader :code

      def initialize(message, code)
        super(message)
        @code = code
      end

      def to_string
        "custom(#{code})"
      end
    end

    error = assert_raises(subclass) { raise subclass.new("mine", 7) }

    assert_equal "mine", error.message
    assert_equal 7, error.code
    assert_equal "custom(7)", HXRuby.stringify(error)
    assert_equal "Exception: custom(7)", error.details
    assert_same error, HxException.caught(error)
    assert_same error, HxException.wrap(error)
    assert(begin
      raise error
    rescue StandardError => rescued
      rescued.equal?(error)
    end)
  end

  def test_hx_value_exception_carries_values_that_are_not_exceptions
    explicit = HxValueException.new(42, HxException.new("before"))

    assert_equal 42, explicit.value
    assert_equal "42", explicit.message
    assert_equal "before", explicit.previous.message
    assert_same explicit, explicit.native
    assert_same explicit, HxException.wrap(explicit)

    caught = HxException.caught("text")
    assert_instance_of HxValueException, caught
    assert_equal "text", caught.value
    assert_equal "text", caught.native
    assert_equal "text", caught.message
    assert_same caught, HxException.wrap(caught)

    carried_nil = HxException.wrap(nil)
    assert_instance_of HxValueException, carried_nil
    assert_nil carried_nil.value
    assert_equal "null", carried_nil.message
  end

  def test_hx_exception_adapts_zero_division_with_a_usable_message
    native_error = assert_raises(ZeroDivisionError) { 1 / 0 }
    adapted = HxException.caught(native_error)

    assert_instance_of HxException, adapted
    assert_equal "divided by 0", adapted.get_message
    assert_equal "divided by 0", adapted.to_string
    assert_same native_error, adapted.native
    assert_same native_error, adapted.unwrap
    assert_nil adapted.previous
    assert_equal [], adapted.get_stack
    assert_same native_error, HxException.thrown(adapted)
  end

  def test_hx_exception_adapts_native_wildcard_catches_and_rethrows_identity
    native_error = begin
      raise ArgumentError, "native failure"
    rescue ArgumentError => error
      error
    end

    adapted = HxException.caught(native_error)

    refute_same native_error, adapted
    assert_equal "native failure", adapted.get_message
    assert_same native_error, adapted.native
    assert_equal native_error.backtrace, adapted.backtrace
    assert_same adapted, HxException.caught(adapted)
    assert_same native_error, HxException.wrap(adapted)
    assert_same native_error, HxException.wrap(native_error)

    reraised = assert_raises(ArgumentError) { raise HxException.wrap(adapted) }
    assert_same native_error, reraised
    assert_equal native_error.backtrace, reraised.backtrace
  end

  def test_hx_exception_preserves_ruby_cause_and_raise_site
    native_error = ArgumentError.new("native failure")
    error = assert_raises(HxException) do
      begin
        raise native_error
      rescue ArgumentError
        raise HxException.new("typed failure")
      end
    end

    assert_same native_error, error.cause
    assert_match(/hxruby_test\.rb:\d+/, error.backtrace.first)
  end

  def test_is_of_type_matches_core_haxe_shapes
    assert HXRuby.is_of_type(1, Int)
    assert HXRuby.is_of_type(1, Float_)
    refute HXRuby.is_of_type(1.5, Int)
    assert HXRuby.is_of_type("ruby", String)
    assert HXRuby.is_of_type(true, Bool)
    assert HXRuby.is_of_type([1, 2], Array)
    assert HXRuby.is_of_type(TestClassForTypeCheck.new, TestClassForTypeCheck)
    assert HXRuby.is_of_type(TestInterfaceImplementor.new, TestInterfaceForTypeCheck)
    assert HXRuby.is_of_type(TestEnumForTypeCheck::Happy.new("Happy", 0), TestEnumForTypeCheck)
    refute HXRuby.is_of_type(nil, Dynamic)
  end

  # The other Haxe targets accept a whole-number Float as an Int when it fits
  # in 32 bits. Ruby does not wrap Int, so an Integer of any size passes.
  def test_is_of_type_accepts_whole_number_floats_in_int32_range_as_int
    assert HXRuby.is_of_type(1.0, Int)
    assert HXRuby.is_of_type(-0.0, Int)
    assert HXRuby.is_of_type(2_147_483_647.0, Int)
    assert HXRuby.is_of_type(-2_147_483_648.0, Int)
    assert HXRuby.is_of_type(3_000_000_000, Int)
    refute HXRuby.is_of_type(1.5, Int)
    refute HXRuby.is_of_type(2_147_483_648.0, Int)
    refute HXRuby.is_of_type(3e9, Int)
    refute HXRuby.is_of_type(Float::NAN, Int)
    refute HXRuby.is_of_type(Float::INFINITY, Int)
    refute HXRuby.is_of_type(-Float::INFINITY, Int)
    refute HXRuby.is_of_type("1", Int)
    assert HXRuby.is_of_type(1.0, Float_)
  end

  def test_checked_cast_passes_nil_and_matching_values_and_raises_the_haxe_error
    instance = TestClassForTypeCheck.new

    assert_same instance, HXRuby.checked_cast(instance, TestClassForTypeCheck)
    assert_nil HXRuby.checked_cast(nil, TestClassForTypeCheck)
    assert_nil HXRuby.checked_cast(nil, Int)
    assert_equal 1.0, HXRuby.checked_cast(1.0, Int)

    error = assert_raises(HxValueException) { HXRuby.checked_cast("text", Int) }
    assert_equal "Class cast error", error.value
    assert_raises(HxValueException) { HXRuby.checked_cast("text", TestClassForTypeCheck) }
    assert_raises(HxValueException) { HXRuby.checked_cast(1.5, Int) }
  end

  def test_array_get_gives_nil_for_a_negative_index_of_an_array_only
    assert_equal 2, HXRuby.array_get([1, 2], 1)
    assert_nil HXRuby.array_get([1, 2], -1)
    assert_nil HXRuby.array_get([1, 2], 2)
    assert_equal "kept", HXRuby.array_get({ -1 => "kept" }, -1)
  end

  def test_array_write_index_refuses_a_negative_index_of_an_array_only
    assert_equal 0, HXRuby.array_write_index(0)
    assert_equal 3, HXRuby.array_write_index(3, [1])
    assert_equal(-1, HXRuby.array_write_index(-1, {}))

    error = assert_raises(HxValueException) { HXRuby.array_write_index(-2) }
    assert_equal "Negative array index: -2", error.value
    assert_raises(HxValueException) { HXRuby.array_write_index(-1, [1]) }
  end

  def test_type_get_class_distinguishes_haxe_instances_from_type_values
    assert_equal String, HXRuby.type_get_class("ruby")
    assert_equal Array, HXRuby.type_get_class([])
    assert_equal TestClassForTypeCheck, HXRuby.type_get_class(TestClassForTypeCheck.new)
    assert_nil HXRuby.type_get_class(Float_)
    assert_nil HXRuby.type_get_class(Int)
    assert_nil HXRuby.type_get_class(Bool)
    assert_nil HXRuby.type_get_class({})
    assert_nil HXRuby.type_get_class(TestClassForTypeCheck)
  end

  def test_type_field_metadata_preserves_haxe_names_and_inheritance
    assert_equal %w[childValue baseMethod baseValue], HXRuby.type_instance_fields(TestTypeFieldChild)
    assert_equal [], HXRuby.type_class_fields(TestTypeFieldChild)
    assert_equal %w[baseStatic], HXRuby.type_class_fields(TestTypeFieldBase)
  end

  def test_reflect_hash_fields_and_copy
    object = { "name" => "ruby", count: nil }

    assert HXRuby.reflect_has_field(object, "name")
    assert HXRuby.reflect_has_field(object, "count")
    assert_equal "ruby", HXRuby.reflect_field(object, "name")
    assert_nil HXRuby.reflect_field(object, "count")

    HXRuby.reflect_set_field(object, "name", "haxe")
    assert_equal "haxe", HXRuby.reflect_field(object, "name")
    assert_equal %w[name count], HXRuby.reflect_fields(object)

    copy = HXRuby.reflect_copy(object)
    HXRuby.reflect_set_field(copy, "name", "ruby")
    assert_equal "haxe", HXRuby.reflect_field(object, "name")
    assert_equal "ruby", HXRuby.reflect_field(copy, "name")

    assert HXRuby.reflect_delete_field(object, "count")
    refute HXRuby.reflect_has_field(object, "count")
    refute HXRuby.reflect_delete_field(object, "missing")
  end

  def test_set_field_refuses_a_field_of_an_array_or_a_string
    list = [1, 2]
    assert_equal "an Array", assert_raises(NoMethodError) { HXRuby.set_field(list, "foo", 1) }.message[/an Array/]
    assert_match(/Cannot set field foo of a String/, assert_raises(NoMethodError) { HXRuby.set_field(+"x", "foo", 1) }.message)
    HXRuby.set_field(list, "length", 1)
    assert_equal [1], list
    tagged = Class.new(Array) { attr_accessor :tag }.new
    HXRuby.set_field(tagged, "tag", "kept")
    assert_equal "kept", tagged.tag
    # The name of Reflect.setField can come from data, so 1.x keeps it quiet.
    assert_equal 1, HXRuby.reflect_set_field(list, "foo", 1)
  end

  def test_set_field_raises_on_nil_and_reflect_set_field_does_not
    object = { "name" => "ruby" }
    box = TestReflectBox.new("typed")

    assert_equal "haxe", HXRuby.set_field(object, "name", "haxe")
    assert_equal "haxe", object["name"]
    HXRuby.set_field(box, "camelValue", "mapped")
    assert_equal "mapped", box.camel_value

    error = assert_raises(NoMethodError) { HXRuby.set_field(nil, "name", "haxe") }
    assert_match(/cannot set field name of nil/, error.message)
    # Haxe leaves these two unspecified for null; docs/profiles.md keeps them ignored in 1.x.
    assert_equal "haxe", HXRuby.reflect_set_field(nil, "name", "haxe")
    assert_equal "haxe", HXRuby.reflect_set_property(nil, "name", "haxe")
  end

  def test_reflect_object_fields_properties_and_methods
    box = TestReflectBox.new("typed")

    assert HXRuby.reflect_has_field(box, "label")
    assert_equal "typed", HXRuby.reflect_field(box, "label")
    HXRuby.reflect_set_field(box, "label", "updated")
    assert_equal "get:updated", HXRuby.reflect_get_property(box, "label")
    HXRuby.reflect_set_property(box, "label", "property")
    assert_equal "set:property", box.label
    assert_equal "box:set:property", HXRuby.reflect_call_method(box, HXRuby.reflect_field(box, "describe"), ["box"])
    assert_equal "pong:set:property", HXRuby.reflect_call_method(box, HXRuby.reflect_field(box, "ping"), [])
    assert_equal "camel", HXRuby.reflect_field(box, "camelValue")
    HXRuby.reflect_set_field(box, "camelValue", "mapped")
    assert_equal "mapped", box.camel_value
    assert_includes HXRuby.reflect_fields(box), "describe"
  end

  def test_reflect_field_of_an_unassigned_compiled_variable_is_null
    object = TestReflectFieldList.new

    assert_nil HXRuby.reflect_field(object, "unset")
    assert_nil HXRuby.value_field(object, "unset")
    assert_nil HXRuby.attribute_field(object, "unset")
    assert_instance_of Method, HXRuby.reflect_field(object, "describe")
  end

  def test_an_untyped_call_gets_a_function_for_its_argument_count
    two = ->(a, b) { [a, b] }
    optional = ->(a, b = 4) { [a, b] }

    assert_same two, HXRuby.callable(two, 2)
    assert_equal [1, nil], HXRuby.callable(two, 1).call(1)
    assert_equal [nil, nil], HXRuby.callable(two, 0).call
    assert_same optional, HXRuby.callable(optional, 1)
    assert_equal [nil, 4], HXRuby.callable(optional, 0).call
    assert_raises(ArgumentError) { HXRuby.callable(two, 3).call(1, 2, 3) }
    # A block from Ruby code accepts every count, and one Array is its arguments.
    assert_equal [1, 2], HXRuby.callable(proc { |a, b| [a, b] }, 1).call([1, 2])
    # No function: the call itself fails, or runs the method `call`.
    assert_nil HXRuby.callable(nil, 1)
    assert_equal 5, HXRuby.callable(Struct.new(:value) { def call(other) = value + other }.new(2), 1).call(3)
  end

  def test_an_untyped_member_call_runs_the_function_that_the_member_holds
    box = TestReflectBox.new("typed")
    record = Struct.new(:handler, :name).new(->(a, b) { [a, b] }, "Ada")

    assert_equal ":typed", HXRuby.called_field(box, "describe", 0).call
    assert_equal [1, 2], HXRuby.called_field(record, "handler", 2).call(1, 2)
    assert_equal [1, nil], HXRuby.called_field(record, "handler", 1).call(1)
    assert_same record.handler, HXRuby.called_field(record, "handler", 0).call
    assert_equal [1, nil], HXRuby.reflect_call_method(record, HXRuby.reflect_field(record, "handler"), [1])
    assert_raises(ArgumentError) { HXRuby.called_field(record, "name", 1).call(1) }
    # A method that Ruby defines, and a member of a Haxe Array, need their arguments.
    assert_raises(ArgumentError) { HXRuby.called_field(record, "instance_variable_get", 0).call }
    assert_raises(ArgumentError) { HXRuby.called_field([1, 2], "join", 0).call }

    assert_same record.handler, HXRuby.function_field(record, "handler")
    assert_instance_of Method, HXRuby.function_field(record, "name")
    assert_equal "pong:typed", HXRuby.function_field(box, "ping").call
    assert_nil HXRuby.function_field(nil, "ping")
  end

  def test_a_structure_method_runs_on_an_object_and_on_an_object_literal
    box = TestReflectBox.new("typed")
    literal = {"size" => -> { 9 }, "hasNext" => -> { false }, name: "Ada"}

    assert_same box, HXRuby.method_receiver(box, "ping")
    assert_nil HXRuby.method_receiver(nil, "ping")
    assert_equal 9, HXRuby.method_receiver(literal, "size").size
    assert_equal false, HXRuby.method_receiver(literal, "hasNext").has_next
    # A Hash from Ruby code without such a function keeps its own methods.
    assert_equal 3, HXRuby.method_receiver(literal, "length").length

    assert_equal 3, HXRuby.iterator({"iterator" => -> { 3 }})
    assert_equal 4, HXRuby.key_value_iterator({"keyValueIterator" => -> { 4 }})
  end

  def test_array_length_is_the_one_field_of_an_array
    array = [1, 2, 3]

    HXRuby.set_field(array, "length", 1)
    assert_equal [1], array
    HXRuby.reflect_set_field(array, "length", 2)
    assert_equal [1, nil], array
    assert_raises(ArgumentError) { HXRuby.set_field(array, "length", -1) }
    assert HXRuby.reflect_has_field(array, "length")
    [array, "text", 5, true].each { |value| refute HXRuby.reflect_has_field(value, "size") }
  end

  def test_field_readers_agree_on_haxe_values
    box = TestReflectBox.new("typed")
    callback = -> { "called" }
    values = [{"label" => "string key"}, {label: "symbol key"}, {}, box, "text", [1, 2], nil, {"label" => callback}, {"label" => box.method(:ping)}]

    %i[value_field attribute_field function_field].each do |reader|
      values.each do |value|
        %w[label length missing].each do |field|
          expected = HXRuby.reflect_field(value, field)
          expected.nil? ? assert_nil(HXRuby.public_send(reader, value, field)) : assert_equal(expected, HXRuby.public_send(reader, value, field))
        end
      end
      # A method of a compiled class is a function value and has not run.
      assert_equal "pong:typed", HXRuby.public_send(reader, box, "ping").call
      assert_equal "static name", HXRuby.public_send(reader, TestReflectRenamed, "name").call
    end
  end

  def test_field_readers_give_the_data_of_ruby_objects
    # Singleton accessors, the way OpenStruct keeps its members.
    open_record = Object.new
    open_record.define_singleton_method(:name) { "Ada" }
    open_record.define_singleton_method(:name=) { |_value| flunk "a read ran the writer" }
    records = [
      Struct.new(:name).new("Ada"),
      Struct.new(:name).new("Ada").freeze,
      Data.define(:name).new(name: "Ada"),
      open_record
    ]

    records.each do |object|
      assert_equal "Ada", HXRuby.value_field(object, "name")
      assert_equal "Ada", HXRuby.attribute_field(object, "name")
      assert_equal "Ada", HXRuby.reflect_field(object, "name").call
    end
    assert_nil HXRuby.value_field(TestRubyRecord.new, "unset")
    assert_nil HXRuby.attribute_field(TestRubyRecord.new, "unset")
    assert_nil HXRuby.value_field(TestRubyRecord.new, "missing")
  end

  # The write would stay on the Method object, and the member would not change.
  def test_a_write_to_a_method_of_a_ruby_object_is_an_error
    record = TestRubyRecord.new
    struct = Struct.new(:inner).new(TestSnakeRecord.new)
    writers = [:set_field, :reflect_set_field, :reflect_set_property]

    writers.product([[record, "destroy"], [record, "label"], [struct, "inner"]]).each do |writer, (object, member)|
      method = HXRuby.reflect_field(object, member)
      error = assert_raises(NoMethodError) { HXRuby.public_send(writer, method, "name", "lost") }
      assert_includes error.message, "field name of the Ruby method #{member}"
      assert_empty method.instance_variables
    end
    assert_nil record.destroyed
  end

  # Haxe code can keep a field on a function value of its own.
  def test_a_write_to_a_haxe_function_value_is_kept
    functions = [
      -> { 1 },
      TestReflectBox.new("typed").method(:ping),
      TestReflectRenamed.method(:name),
      "text".method(:upcase),
      [1].method(:pop),
      HXRuby.method_value([1], :push, ->(item) { item })
    ]

    functions.each do |function|
      assert_equal 2, HXRuby.set_field(function, "tag", 2)
      assert_equal 2, HXRuby.reflect_field(function, "tag")
    end
  end

  # A read of an absent optional field must not freeze or print the object.
  def test_value_field_never_runs_a_method_that_every_ruby_object_has
    [TestReflectBox.new("typed"), TestRubyRecord.new, Struct.new(:name).new("Ada")].each do |object|
      assert_output("") do
        %w[freeze display method dup clone tap hash].each do |field|
          next if object.is_a?(Struct) && field == "hash"

          assert_nil HXRuby.value_field(object, field), field
        end
      end
      refute_predicate object, :frozen?
    end
  end

  # Ruby 4.0 has OpenStruct only as a bundled gem, so it can be missing here.
  def test_field_readers_give_the_data_of_an_open_struct
    begin
      require "ostruct"
    rescue LoadError
      skip "the ostruct gem is not available on Ruby #{RUBY_VERSION}"
    end
    object = OpenStruct.new(name: "Ada")

    assert_equal "Ada", HXRuby.value_field(object, "name")
    assert_equal "Ada", HXRuby.attribute_field(object, "name")
    assert_equal "Ada", HXRuby.reflect_field(object, "name").call
    assert_nil HXRuby.value_field(object, "missing")
  end

  def test_only_a_typed_value_read_runs_a_computed_ruby_method
    record = TestRubyRecord.new

    assert_equal "computed", HXRuby.value_field(record, "label")
    assert_raises(NameError) { HXRuby.value_field(record, "broken") }
    assert_equal 6, HXRuby.attribute_field(record, "scale").call(3)
    %i[reflect_field reflect_get_property attribute_field].each do |reader|
      assert_instance_of Method, HXRuby.public_send(reader, record, "label")
      assert_instance_of Method, HXRuby.public_send(reader, record, "destroy")
    end
    assert HXRuby.reflect_has_field(record, "destroy")
    HXRuby.reflect_copy(record)
    assert_nil record.destroyed
  end

  def test_a_camel_case_field_is_the_snake_case_member_of_a_ruby_object
    open_record = Object.new.tap do |object|
      value = 1
      object.define_singleton_method(:user_id) { value }
      object.define_singleton_method(:user_id=) { |other| value = other }
    end
    [TestSnakeRecord.new, Struct.new(:user_id).new(1), open_record].each do |record|
      %i[value_field attribute_field].each { |reader| assert_equal 1, HXRuby.public_send(reader, record, "userId") }
      assert HXRuby.reflect_has_field(record, "userId")
      assert_equal 5, HXRuby.set_field(record, "userId", 5)
      assert_equal 5, record.user_id
      HXRuby.set_field(record, "userId", HXRuby.value_field(record, "userId") + 1)
      assert_equal 6, record.user_id
      refute_includes record.instance_variables, :@userId
    end
  end

  def test_reflection_finds_the_snake_case_member_and_never_runs_it
    record = TestSnakeRecord.new

    assert_equal 1, HXRuby.reflect_field(record, "userId")
    assert_equal 1, HXRuby.reflect_get_property(record, "userId")
    assert_equal "Ada Lovelace", HXRuby.value_field(record, "fullName")
    assert_equal "Hi Ada", HXRuby.reflect_field(record, "greetWith").call("Hi")
    %i[reflect_field reflect_get_property attribute_field].each do |reader|
      %w[fullName deleteAll].each { |field| assert_instance_of Method, HXRuby.public_send(reader, record, field) }
      assert_nil HXRuby.public_send(reader, record, "toString")
    end
    assert HXRuby.reflect_has_field(record, "deleteAll")
    refute HXRuby.reflect_has_field(record, "toString")
    HXRuby.reflect_copy(record)
    assert_nil record.deleted
    # A method that every Ruby object has is no field, in either spelling.
    assert_nil HXRuby.value_field(record, "objectId")
    # A listed name is a name that Ruby has.
    assert_includes HXRuby.reflect_fields(record), "user_id"
    refute_includes HXRuby.reflect_fields(record), "userId"

  end

  # The name of a reflective write can come from input. An application that
  # refuses `is_admin` must stay protected when the input says `isAdmin`.
  def test_a_reflective_write_never_reaches_the_snake_case_member
    record = TestSnakeRecord.new

    HXRuby.reflect_set_field(record, "userId", 7)
    HXRuby.reflect_set_property(record, "userId", 8)
    assert_equal 1, record.user_id
    assert HXRuby.reflect_delete_field(record, "userId")
    refute HXRuby.reflect_delete_field(record, "userId")
    assert_equal 1, record.user_id
  end

  def test_the_exact_member_wins_over_the_snake_case_member
    record = Struct.new(:userId, :user_id).new("exact", "snake")
    assert_equal "exact", HXRuby.value_field(record, "userId")
    HXRuby.set_field(record, "userId", "written")
    assert_equal %w[written snake], record.to_a

    # An exact reader, or an exact instance variable, is a member too.
    exact_reader = Class.new do
      attr_reader :userId
      attr_accessor :user_id
    end.new
    exact_reader.user_id = "snake"
    refute HXRuby.reflect_delete_field(exact_reader, "userId")
    HXRuby.set_field(exact_reader, "userId", "written")
    assert_equal %w[written snake], [exact_reader.userId, exact_reader.user_id]
    exact_variable = TestSnakeRecord.new
    exact_variable.instance_variable_set(:@userId, "exact")
    HXRuby.set_field(exact_variable, "userId", "written")
    assert_equal ["written", 1], [HXRuby.value_field(exact_variable, "userId"), exact_variable.user_id]
  end

  # Without a public writer a snake-case member behaves as an exact one does:
  # the value goes into its instance variable, and reads give it back.
  def test_a_camel_case_write_without_a_writer
    record = TestSnakeRecord.new
    HXRuby.set_field(record, "readOnly", "written")
    HXRuby.set_field(record, "unsetReader", "stored")
    assert_equal %w[written stored], [record.read_only, record.unset_reader]

    HXRuby.set_field(record, "secretCode", 1)
    HXRuby.set_field(record, "noSuchMember", 2)
    assert_equal [1, 2], [HXRuby.value_field(record, "secretCode"), HXRuby.value_field(record, "noSuchMember")]
    refute_includes record.instance_variables, :@no_such_member

    assert_raises(FrozenError) { HXRuby.set_field(TestSnakeRecord.new.freeze, "userId", 2) }
    assert_raises(FrozenError) { HXRuby.set_field(Struct.new(:user_id).new(1).freeze, "userId", 2) }
    data = Data.define(:user_id).new(user_id: 1)
    assert_raises(FrozenError) { HXRuby.set_field(data, "userId", 2) }
    assert_equal 1, HXRuby.value_field(data, "userId")
    assert_equal 1, HXRuby.attribute_field(data, "userId")
  end

  # `_id` and `id` are two names here: Haxe code marks foreign objects with
  # underscore names (`__id`), and a marker must not overwrite an attribute.
  def test_a_name_with_an_edge_underscore_has_no_other_spelling
    record = Struct.new(:id, :user_id).new(1, 2)
    %w[_id __id id_ _userId userId_].each do |field|
      assert_nil HXRuby.value_field(record, field), field
      HXRuby.reflect_set_field(record, field, "marker")
      assert_equal "marker", HXRuby.reflect_field(record, field), field
    end
    assert_equal [1, 2], record.to_a
  end

  def test_only_other_ruby_objects_have_the_snake_case_spelling
    hash = {"user_id" => 1}
    assert_nil HXRuby.value_field(hash, "userId")
    HXRuby.set_field(hash, "userId", 2)
    assert_equal({"user_id" => 1, "userId" => 2}, hash)
    # Haxe gives these values their own members.
    refute HXRuby.reflect_has_field([], "deleteAt")
    refute HXRuby.reflect_has_field("text", "eachChar")
    box = TestReflectBox.new("typed")
    HXRuby.reflect_set_field(box, "addedLater", 1)
    assert_equal 1, box.instance_variable_get(:@added_later)
  end

  # Ruby code that made a Hash with Symbol keys sees the value that Haxe wrote
  # under its own key, and the documented String key is always there.
  def test_a_source_write_updates_both_keys_of_a_field
    writers = {
      "write" => ->(hash) { HXRuby.set_field(hash, "title", 2) },
      "compound write" => ->(hash) { HXRuby.set_field(hash, "title", HXRuby.value_field(hash, "title") + 1) }
    }
    writers.each do |label, write|
      symbols = {title: 1, other: 0}
      2.times do |index|
        write.call(symbols)
        assert_equal symbols[:title], symbols["title"], label
        assert_equal(label == "write" ? 2 : 2 + index, symbols[:title], label)
      end
      assert_equal 0, symbols[:other]
      refute symbols.key?("other")
      assert_equal %w[title other], HXRuby.reflect_fields(symbols), label

      strings = {"title" => 1}
      write.call(strings)
      assert_equal({"title" => 2}, strings, label)
      assert_raises(FrozenError, label) { write.call({title: 1}.freeze) }
    end
    empty = {title: nil}
    HXRuby.set_field(empty, "title", 1)
    assert_equal 1, empty[:title]
  end

  # The name of a reflective write can come from input, so it never changes a
  # value that Ruby code keeps under a Symbol.
  def test_a_reflective_write_changes_the_string_key_only
    %i[reflect_set_field reflect_set_property].each do |writer|
      hash = {admin: false}
      HXRuby.public_send(writer, hash, "admin", true)
      assert_equal({admin: false, "admin" => true}, hash)
    end
  end

  def test_a_new_hash_field_gets_a_string_key
    %i[set_field reflect_set_field].each do |writer|
      [{}, {other: 0}, Hash.new { |_hash, _key| flunk "a write ran the default block" }].each do |hash|
        assert_equal 1, HXRuby.public_send(writer, hash, "title", 1)
        assert_equal "title", hash.keys.last
      end
    end
    # These bytes have no Symbol.
    invalid = {}
    HXRuby.reflect_set_field(invalid, "\xff", 1)
    assert HXRuby.reflect_delete_field(invalid, "\xff")
    assert_empty invalid
  end

  # Input that names a field reaches that name only. An application that
  # refuses `is_admin` by name stays protected with either kind of key.
  def test_a_hash_write_never_reaches_another_name
    hash = {is_admin: false}
    %w[isAdmin IS_ADMIN is_admin= :is_admin].each { |name| HXRuby.reflect_set_field(hash, name, true) }
    assert_equal false, hash[:is_admin]
    assert_equal false, HXRuby.reflect_field(hash, "is_admin")
    HXRuby.set_field(hash, "isAdmin", true)
    assert_equal false, hash[:is_admin]
  end

  def test_a_deleted_field_is_absent_with_either_key_or_both
    [{"title" => 1}, {title: 1}, {title: 1, "title" => 2}].each do |hash|
      assert HXRuby.reflect_delete_field(hash, "title")
      refute HXRuby.reflect_has_field(hash, "title")
      assert_empty hash
      refute HXRuby.reflect_delete_field(hash, "title")
    end
    assert_raises(FrozenError) { HXRuby.reflect_delete_field({title: 1}.freeze, "title") }
  end

  def test_a_native_iterator_has_the_haxe_name_of_next
    iterator = HXRuby.reflect_field([1], "iterator").call
    assert_equal [true, 1, false], %w[hasNext next hasNext].map { |name| HXRuby.reflect_field(iterator, name).call }
  end

  def test_a_copy_of_a_symbol_key_hash_is_independent
    hash = {title: 1}
    copy = HXRuby.reflect_copy(hash)
    HXRuby.set_field(copy, "title", 2)
    assert_equal [1, 2], [hash[:title], copy[:title]]
    refute hash.key?("title")
  end

  def test_the_table_of_converted_names_is_bounded_and_safe_to_share
    record = TestSnakeRecord.new
    limit = HXRuby::RUBY_METHOD_NAME_LIMIT
    (limit * 2 + 3).times { |index| HXRuby.reflect_field(record, "dataName#{index}") }
    names = HXRuby.instance_variable_get(:@ruby_method_names)
    assert_operator names.size, :<=, limit
    assert_predicate names, :frozen?
    # The caller can change its own String later.
    field = +"userId"
    assert_equal "user_id", HXRuby.reflect_ruby_method_name(field)
    field << "s"
    assert_equal "user_ids", HXRuby.reflect_ruby_method_name(field)
    results = 8.times.map do
      Thread.new { 300.times.all? { |index| HXRuby.reflect_ruby_method_name("sharedName#{index}") == "shared_name#{index}" } }
    end
    assert results.all?(&:value)
  end

  def test_reflect_fields_of_a_compiled_instance_lists_only_variables
    assert_equal %w[camelValue hash unset], HXRuby.reflect_fields(TestReflectFieldList.new)
  end

  def test_reflect_reads_the_inline_constants_of_a_compiled_class
    type = TestReflectInlineConstants

    assert_equal %w[limit name owner plain], HXRuby.reflect_fields(type)
    assert_equal 3, HXRuby.reflect_field(type, "limit")
    assert_equal 3, HXRuby.value_field(type, "limit")
    assert_equal 3, HXRuby.reflect_get_property(type, "limit")
    assert_nil HXRuby.reflect_field(type, "name")
    assert_equal TestReflectFieldList, HXRuby.reflect_field(type, "owner")
    assert_instance_of Method, HXRuby.reflect_field(type, "plain")
    assert HXRuby.reflect_has_field(type, "limit")
    refute HXRuby.reflect_has_field(type, "missing")
    assert_nil HXRuby.reflect_field(type, "missing")
    HXRuby.reflect_set_field(type, "limit", 4)
    assert_equal 4, HXRuby.reflect_field(type, "limit")
  ensure
    HXRuby.reflect_delete_field(type, "limit")
  end

  def test_json_of_a_compiled_instance_holds_only_variables
    assert_equal %w[camelValue hash unset], HXRuby.json_prepare(TestReflectFieldList.new).keys
  end

  def test_reflect_uses_the_ruby_names_a_class_declares
    object = TestReflectRenamed.new

    assert_equal 7, HXRuby.reflect_field(object, "hash")
    assert_equal 1, HXRuby.reflect_field(object, "_x")
    assert_equal 2, HXRuby.reflect_field(object, "x")
    HXRuby.reflect_set_field(object, "hash", 8)
    HXRuby.reflect_set_field(object, "_x", 3)
    assert_equal 8, object.hash_
    assert_equal 3, object._x
    assert_equal 2, object.x
    assert HXRuby.reflect_has_field(object, "hash")
    assert_equal "send:5", HXRuby.reflect_call_method(object, HXRuby.reflect_field(object, "send"), [5])
    assert_equal "static name", HXRuby.reflect_call_method(TestReflectRenamed, HXRuby.reflect_field(TestReflectRenamed, "name"), [])
    fields = HXRuby.reflect_fields(object)
    assert_includes fields, "hash"
    assert_includes fields, "_x"
    refute_includes fields, "hash_"
    # Object#hash is untouched, so the object still works as a Hash key.
    assert_equal 1, {object => 1}[object]
  end

  def test_an_object_with_a_call_method_is_not_a_function_value
    object = TestReflectRenamed.new

    refute HXRuby.reflect_is_function(object)
    assert_nil HXRuby.reflect_call_method(nil, object, [])
    assert HXRuby.reflect_is_function(-> { 1 })
    assert HXRuby.reflect_is_function(object.method(:call))
  end

  def test_reflect_predicates_and_type_field_lists
    box = TestReflectBox.new("typed")
    method = HXRuby.reflect_field(box, "describe")
    var_args = HXRuby.reflect_make_var_args(->(values) { values.sum })

    assert_equal 6, var_args.call(1, 2, 3)
    assert HXRuby.reflect_is_function(var_args)
    assert_operator HXRuby.reflect_compare(1, 2), :<, 0
    # The interpreter gives -1 when one side is null, whichever side it is.
    assert_equal(-1, HXRuby.reflect_compare(nil, "a"))
    assert_equal(-1, HXRuby.reflect_compare("a", nil))
    assert_equal(-1, HXRuby.reflect_compare(nil, 1))
    assert_equal 0, HXRuby.reflect_compare(nil, nil)
    assert HXRuby.reflect_compare_methods(method, HXRuby.reflect_field(box, "describe"))
    assert HXRuby.reflect_is_object(box)
    assert HXRuby.reflect_is_object("yes")
    assert HXRuby.reflect_is_enum_value(TestEnumForTypeCheck::Happy.new("Happy", 0))
    assert_includes HXRuby.type_instance_fields(TestReflectBox), "describe"
    assert_includes HXRuby.type_class_fields(TestReflectStatics), "answer"
  end

  def test_math_helpers_preserve_haxe_shapes
    assert_equal 0, HXRuby.math_round(-0.5)
    assert_equal 1, HXRuby.math_round(0.5)
    assert_equal 3.0, HXRuby.math_unary(:sqrt, 9)
    # Results are the platform's IEEE values, as on every other Haxe target.
    # They are not rounded to 0 or 1: sin(1e-13) is 1e-13, not 0.
    assert_equal Math.sin(Math::PI), HXRuby.math_unary(:sin, Math::PI)
    assert_in_delta 0.0, HXRuby.math_unary(:sin, Math::PI), 1.0e-15
    assert_in_delta 0.0, HXRuby.math_unary(:cos, Math::PI / 2), 1.0e-15
    assert_equal(-1.0, HXRuby.math_unary(:sin, Math::PI * 3 / 2))
    assert_equal 1.0e-13, HXRuby.math_unary(:sin, 1.0e-13)
    assert_operator HXRuby.math_unary(:cos, 1.0e-7), :<, 1.0
    assert_equal 1.0e-13, HXRuby.math_binary(:atan2, 1.0e-13, 1.0)
    assert HXRuby.math_nan?(HXRuby.math_unary(:sqrt, -1))
    assert HXRuby.math_nan?(Float::NAN)
    refute HXRuby.math_nan?(1)
    assert_in_delta 0.5, HXRuby.math_divide(1, 2), 0.0001
    assert_equal Float::INFINITY, HXRuby.math_divide(1, 0)
    assert_equal(-Float::INFINITY, HXRuby.math_divide(-1, 0))
    assert HXRuby.math_nan?(HXRuby.math_divide(0, 0))
    assert_equal(-1.5, HXRuby.math_remainder(-101.5, 100))
    assert_equal(-1, HXRuby.math_remainder(-101, 100))
    assert HXRuby.math_nan?(HXRuby.math_remainder(5.0, 0.0))
    assert_raises(ZeroDivisionError) { HXRuby.math_remainder(5, 0) }
    assert_equal Float::INFINITY, HXRuby.math_fround(Float::INFINITY)
    assert_equal(-Float::INFINITY, HXRuby.math_ffloor(-Float::INFINITY))
    assert HXRuby.math_nan?(HXRuby.math_fceil(Float::NAN))
    assert_equal 2.0, HXRuby.math_fround(1.5)
  end

  def test_math_pow_is_float_arithmetic
    # Ruby Integer#** returns a Rational for a negative exponent.
    assert_equal 0.5, HXRuby.math_pow(2, -1)
    assert_instance_of Float, HXRuby.math_pow(2, -1)
    assert_instance_of Float, HXRuby.math_pow(2, 3)
    assert_equal 8.0, HXRuby.math_pow(2, 3)
    assert_equal Float::INFINITY, HXRuby.math_pow(0, -1)
    assert_equal Float::INFINITY, HXRuby.math_pow(10, 400)
    assert_in_delta 1.4142135623730951, HXRuby.math_pow(2, 0.5), 1.0e-15
    assert HXRuby.math_nan?(HXRuby.math_pow(-8, 1.0 / 3))
    assert HXRuby.math_nan?(HXRuby.math_pow(Float::NAN, 2))
  end

  # A plain walk over the code points, with the Haxe rules for a negative or
  # out-of-range position. The runtime helpers use Ruby `String#[]`, which has
  # a constant-time path for ASCII text; they must return exactly what the walk
  # returns, for every string and every position.
  module ReferenceStringWalk
    module_function

    def char_at(value, position)
      index = position.to_i
      return "" if index.negative?

      value.to_s.each_char.with_index { |char, offset| return char if offset == index }
      ""
    end

    def char_code_at(value, position)
      index = position.to_i
      return nil if index.negative?

      value.to_s.each_char.with_index { |char, offset| return char.ord if offset == index }
      nil
    end

    def substr(value, position, count = nil)
      chars = value.to_s.each_char.to_a
      total = chars.length
      start = position.to_i
      start = total + start if start.negative?
      start = 0 if start.negative?
      return "" if start >= total

      finish = total
      unless count.nil?
        length = count.to_i
        finish = length.negative? ? total + length : start + length
      end
      return "" if finish <= start

      chars[start...finish].join
    end
  end

  # Short and long strings in each class that Ruby indexes differently: ASCII,
  # Basic Multilingual Plane only, and with characters outside it.
  def string_access_subjects
    seeds = ["", "abc", "héllo wörld", "яблоко", "a😀b", "😀😀", "é😀я𠜎z"]
    long = seeds.reject(&:empty?).map { |seed| seed * (256 / seed.bytesize + 2) }
    seeds + long
  end

  def test_string_access_matches_the_reference_walk
    string_access_subjects.each do |subject|
      edge = subject.length * 2 + 2
      positions = ((-3..7).to_a + ((edge - 6)..edge).to_a + [subject.length - 1, subject.length]).uniq
      positions.each do |position|
        assert_equal ReferenceStringWalk.char_at(subject, position), HXRuby.string_char_at(subject, position),
          "charAt(#{position}) of #{subject[0, 12].inspect} (#{subject.bytesize} bytes)"
        expected_code = ReferenceStringWalk.char_code_at(subject, position)
        if expected_code.nil?
          assert_nil HXRuby.string_char_code_at(subject, position)
        else
          assert_equal expected_code, HXRuby.string_char_code_at(subject, position),
            "charCodeAt(#{position}) of #{subject[0, 12].inspect} (#{subject.bytesize} bytes)"
        end
        [nil, -100, -2, -1, 0, 1, 2, 3, edge].each do |count|
          assert_equal ReferenceStringWalk.substr(subject, position, count), HXRuby.string_substr(subject, position, count),
            "substr(#{position}, #{count.inspect}) of #{subject[0, 12].inspect} (#{subject.bytesize} bytes)"
        end
      end
    end
  end

  # One unit for every operation: a position that one helper returns is valid
  # for the others (docs/string-index-units.md).
  def test_string_positions_agree_across_helpers
    text = "é😀я𠜎z"
    text.each_char.with_index do |char, index|
      assert_equal index, HXRuby.string_index_of(text, char)
      assert_equal char, HXRuby.string_char_at(text, index)
      assert_equal char.ord, HXRuby.string_char_code_at(text, index)
      assert_equal char, HXRuby.string_substr(text, index, 1)
      assert_equal char, HXRuby.string_substring(text, index, index + 1)
    end
    assert_equal text.length, HXRuby.string_split(text, "").length
  end

  # The compiler lowers `for (i in 0...text.length)` with character reads to
  # `text.each_char` (RubyStringLoopLowering). That is exact only if, at every
  # position in range, `each_char` yields what the helpers read, also for the
  # binary and broken text that the interpreter oracle cannot make.
  def test_each_char_yields_what_the_helpers_read_in_range
    subjects = string_access_subjects + ["\xC3\xA9\xFFa".b, (+"a\xFFb").force_encoding(Encoding::UTF_8)]
    subjects.each do |subject|
      visited = 0
      subject.each_char.with_index do |char, index|
        visited += 1
        assert_equal HXRuby.string_char_at(subject, index), char
        assert_equal HXRuby.string_substr(subject, index, 1), char
        if char.valid_encoding?
          assert_equal HXRuby.string_char_code_at(subject, index), char.ord
          assert_equal HXRuby.string_tools_fast_code_at(subject, index), char.ord
        else
          # A broken character raises from `ord` in both forms, at the same read.
          assert_raises(ArgumentError) { HXRuby.string_char_code_at(subject, index) }
          assert_raises(ArgumentError) { char.ord }
        end
      end
      assert_equal subject.length, visited, "each_char of #{subject[0, 12].inspect} (#{subject.bytesize} bytes)"
    end
  end

  # Binary bytes that are not valid UTF-8 are read as bytes.
  def test_string_access_reads_binary_strings_by_byte
    bytes = "\xC3\xA9\xFF".b
    assert_equal 0xFF, HXRuby.string_char_code_at(bytes, 2)
    assert_equal "\xA9\xFF".b, HXRuby.string_substr(bytes, 1)
  end

  # The receiver must be a String, as on the interpreter: nil and an Integer
  # raise NoMethodError from `to_str`. A position is still converted.
  def test_string_access_reads_only_a_string_receiver
    assert_raises(NoMethodError) { HXRuby.string_char_at(123, 1) }
    assert_raises(NoMethodError) { HXRuby.string_char_code_at(123, 1) }
    assert_raises(NoMethodError) { HXRuby.string_substr(123, 1) }
    assert_equal "b", HXRuby.string_char_at("abc", 1.9)
  end

  # The runtime keeps no per-String cache, so a String that hand-written Ruby
  # changes in place is read as it is now.
  def test_string_access_reads_a_string_that_ruby_changed_in_place
    text = +("é" * 300)
    assert_equal 233, HXRuby.string_char_code_at(text, 1)

    text.prepend("😀")
    assert_equal 0x1F600, HXRuby.string_char_code_at(text, 0)
    assert_equal 233, HXRuby.string_char_code_at(text, 1)
    assert_equal "é", HXRuby.string_substr(text, 1, 1)
  end

  def test_stringify_returns_strings_unchanged
    text = "plain"
    assert_same text, HXRuby.stringify(text)
  end

  # Haxe values have no member of these names, but 1.x lets an untyped call reach
  # the Ruby method. A Ruby object keeps its methods for reads too.
  def test_ruby_base_methods_are_calls_and_no_fields_of_haxe_values
    assert_nil HXRuby.reflect_field(5, "abs")
    refute HXRuby.reflect_has_field(5, "abs")
    assert_equal 5, HXRuby.called_field(-5, "abs", 0).call
    object = TestJsonFieldBase.new
    assert_nil HXRuby.reflect_field(object, "freeze")
    refute HXRuby.reflect_has_field(object, "freeze")
    assert_same object, HXRuby.called_field(object, "freeze", 0).call
    path = Pathname.new("a")
    assert_equal path.hash, HXRuby.reflect_field(path, "hash").call
    assert HXRuby.reflect_has_field(path, "hash")
  end

  def test_attribute_field_reads_the_text_of_an_exception
    assert_equal "no", HXRuby.attribute_field(KeyError.new("no"), "message")
    assert_equal "no", HXRuby.attribute_field(HxException.new("no"), "message")
    assert_kind_of Method, HXRuby.attribute_field(KeyError.new("no"), "full_message")
  end

  def test_stack_frames_reads_both_ruby_formats
    lines = ["/app/main.rb:4:in 'Main.run'", "/app/main.rb:5:in 'block (2 levels) in Haxe::Http#request'", "main.rb:6:in `run'",
             "main.rb:7:in `block in run'", "main.rb:8:in '<main>'", "main.rb:9", "not a frame"]
    frames = HXRuby.stack_frames(lines).map { |frame| frame.values_at("owner", "method", "file", "line") }
    assert_equal [["Main", "run", "/app/main.rb", 4], ["Haxe::Http", "request", "/app/main.rb", 5], [nil, "run", "main.rb", 6],
                  [nil, "run", "main.rb", 7], [nil, nil, "main.rb", 8], [nil, nil, "main.rb", 9]], frames
  end

  # The matches are checked in test/differential/ereg_pattern_syntax. This is the
  # Ruby text of the cases that the interpreter cannot check.
  def test_regexp_source_keeps_ruby_syntax
    assert_equal "\\A\\d+\\Z", HXRuby.regexp_source("^\\d+$", false)
    assert_equal "^\\d+$", HXRuby.regexp_source("^\\d+$", true)
    assert_equal "[a-z&&[^aeiou]]", HXRuby.regexp_source("[a-z&&[^aeiou]]", false)
    assert_equal "\\h{2}(?<=a)[^$]", HXRuby.regexp_source("\\h{2}(?<=a)[^$]", false)
    assert_equal "\\k<gone>(?i:a", HXRuby.regexp_source("\\k<gone>(?i:a", false)
  end

  private

  # Sets the runtime's memo of whether the loaded json gem needs the scan, so
  # both branches run whichever json version this test process loaded.
  def with_json_lax_parser(value)
    saved = HXRuby.instance_variable_get(:@json_lax_parser)
    HXRuby.instance_variable_set(:@json_lax_parser, value)
    yield
  ensure
    HXRuby.instance_variable_set(:@json_lax_parser, saved)
  end
end
