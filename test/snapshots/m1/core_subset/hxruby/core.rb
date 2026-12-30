# frozen_string_literal: true

# SPDX-License-Identifier: MIT
# Copyright (c) 2026 fullofcaffeine and the reflaxe.ruby contributors.
# Licence text: https://github.com/fullofcaffeine/reflaxe.ruby/blob/main/LICENSE-OUTPUT.md

# Each compiled output writes its own copy of this file, so one Ruby process
# can load two copies: two libraries, or a Rails app and the hxruby gem. When
# the runtime in use came from a file with the same text, this copy stops
# here and Ruby does not define every method again. When the text differs
# (another compiler version), it warns once and then replaces the runtime in
# use, as earlier 1.x releases did. See "Two Outputs In One Process" in
# docs/getting-started.md.
if defined?(::HXRuby.stringify) && (loaded = ::HXRuby.method(:stringify).source_location&.first) && loaded != __FILE__
  return if (File.binread(loaded) rescue nil) == File.binread(__FILE__)

  warn("hxruby: this process loads two different hxruby runtimes:\n  #{loaded}\n  #{__FILE__}\n" \
       "The second replaces the first, so code compiled with one runs on the other. Give each library\n" \
       "its own -D reflaxe_ruby_namespace_root=<Module> (docs/getting-started.md, \"Two Outputs In One Process\").")
end

module HXRuby
  class NativeIterator
    def initialize(values)
      @values = values
      @index = 0
    end

    def has_next
      @index < @values.length
    end

    def next_
      value = @values[@index]
      @index += 1
      value
    end

    # An untyped `iterator.next()` looks for the Haxe name, as it finds
    # `has_next` for `hasNext`.
    alias next next_
  end

  class KeyValueEntry
    attr_reader :key, :value

    def initialize(key, value)
      @key = key
      @value = value
    end
  end

  # The iterator that `keyValueIterator()` of an Array gives when Haxe does
  # not inline the call: a method value, an untyped receiver, a structure
  # type. Its type is the Haxe class haxe.iterators.ArrayKeyValueIterator,
  # and Haxe inlines that class's `hasNext` and `next` into a loop over such
  # a value, so the loop reads and writes `current` and reads `array` here.
  # It reads the array as the loop runs, as that class does: an element added
  # during the loop is visited. It answers the Haxe name and fields of that
  # class, so an untyped `hasNext()` finds `has_next` and its text is the
  # class name, as on the interpreter.
  class ArrayKeyValueIterator
    attr_accessor :current, :array

    def self.__hx_name
      "haxe.iterators.ArrayKeyValueIterator"
    end

    def self.__hx_fields
      {instance: %w[array current hasNext next], static: []}
    end

    def initialize(array)
      @current = 0
      @array = array
    end

    def has_next
      @current < @array.length
    end

    def next_
      key = @current
      @current += 1
      KeyValueEntry.new(key, @array[key])
    end
  end

  # Runs one function for a call of any method; see `method_receiver`.
  class FunctionReceiver < BasicObject
    def initialize(function)
      @function = function
    end

    def method_missing(_method, *args)
      @function.call(*args)
    end

    def respond_to_missing?(_method, _all = false)
      true
    end
  end

  # A finite Float inside a value prepared for Ruby's JSON generator. The
  # generator calls `to_json`, which writes the Haxe text (`1` for 1.0) where
  # `Float#to_json` would write `1.0`.
  class JsonFloat
    def initialize(text)
      @text = text
    end

    def to_json(*)
      @text
    end
  end

  # A JSON document prefix that ends where Haxe's parser stops: at a `/`
  # outside a string, which starts a comment, or at a backslash that starts
  # an escape other than \" \\ \/ \b \f \n \r \t \u. Whole strings are
  # skipped, so a URL inside a string never matches. The possessive
  # quantifiers keep the scan linear.
  JSON_LAX_SYNTAX = %r{
    \A [^"/]*+
    (?: " [^"\\]*+ (?: \\["\\/bfnrtu] [^"\\]*+ )*+ " [^"/]*+ )*+
    (?: / | " [^"\\]*+ (?: \\["\\/bfnrtu] [^"\\]*+ )*+ \\ )
  }x

  # One escape of a JSON text. `lone` is half of a surrogate pair without its
  # other half. The last branch takes the second backslash of an escaped
  # backslash, so the text `\\ud800` holds no such escape.
  JSON_ESCAPE = /\\(?:u[dD][89abAB]\h{2}\\u[dD][c-fC-F]\h{2}|(?<lone>u[dD][89a-fA-F]\h{2})|.)/mn

  # The parts of a Haxe pattern that Ruby can read in another way: an escape, a
  # whole character class, the opening of a group, or one of `( ) | ^ $ #`.
  REGEXP_TOKEN = /
    \\Q.*?(?:\\E|\z) | \\[gk](?:\{[^}]*\}|<[^>]*>|'[^']*') | \\g-?\d+ | \\x\{ | \\[pP][^{] | \\.
    | \[\^?\]?(?:\\.|\[:\^?\w+:\]|[^\]\\])*\]
    | \(\?\#[^)]*\) | \(\?P[=>]\w+\) | \(\?P?<\w+> | \(\?'\w+' | \(\?[imsx-]+[:)] | \(\?\([^)]*\) | \(\?(?:<?[=!]|[:>|])
    | [()|^$\#\n]
  /mx

  # Finds a pattern that needs more than its anchors rewritten: a `(?` group that
  # Ruby does not read as Haxe does, an escape of regexp_escape_source, or a
  # class with `[` or `&&`. Most patterns have none, and stay on a short path.
  REGEXP_FOREIGN_SYNTAX = /\(\?(?:[^:=!><|]|<[^=!])|\\(?:[QEgN]|x\{|k[{'<]|[pP][^{])|\[[^\]]*(?:\[|&&)/

  RUBY_MATH_UNARY = {
    sin: ::Math.method(:sin),
    cos: ::Math.method(:cos),
    tan: ::Math.method(:tan),
    asin: ::Math.method(:asin),
    acos: ::Math.method(:acos),
    atan: ::Math.method(:atan),
    log: ::Math.method(:log),
    sqrt: ::Math.method(:sqrt)
  }.freeze
  RUBY_MATH_BINARY = {
    atan2: ::Math.method(:atan2)
  }.freeze
  # A whole-number Float in this range passes Std.isOfType(value, Int), as on
  # the other Haxe targets.
  INT32_RANGE = (-2_147_483_648..2_147_483_647)
  # Haxe std types that have another Ruby constant, so that Ruby's own `Math`
  # module, `date` library, and `Exception` stay untouched. The Haxe name still
  # resolves to the Haxe type, never to the native constant.
  HAXE_STD_CONSTANTS = {
    "Math" => :HxMath,
    "Date" => :HxDate,
    "haxe.Exception" => :HxException,
    "haxe.ValueException" => :HxValueException
  }.freeze

  RUBY_RESERVED_METHOD_NAMES = %w[
    BEGIN END alias and begin break case class def defined? do else elsif end
    ensure false for if in module next nil not or redo rescue retry return self
    super then true undef unless until when while yield
  ].freeze

  # The most names that reflect_ruby_method_name keeps. A program has few
  # distinct field names; only names from data can reach the limit.
  RUBY_METHOD_NAME_LIMIT = 512
  @ruby_method_names = {}.freeze

  # The answer of `reflect_renamed_members` for most classes. Each access of a
  # field by name asks, so the answer is no new Hash.
  NO_RENAMED_MEMBERS = {}.freeze

  module_function

  # Haxe text of a value, for `Std.string`, String `+`, `trace`, and
  # `Sys.println`. Both profiles use it, and it is the text that the Haxe
  # interpreter prints (docs/profiles.md, "Text Of Values"). Ruby `to_s` and
  # `inspect` stay the text of Ruby-owned objects and of direct Ruby calls.
  # The result is always a String, never nil: a `toString` that returns null
  # gives `null`, as on the interpreter. The compiler relies on this when it
  # uses the result of `Std.string` without a second conversion.
  def stringify(value)
    case value
    when String then value
    when nil then "null"
    when true then "true"
    when false then "false"
    when Integer then value.to_s
    when Float then float_string(value)
    when Array then "[" + value.map { |entry| stringify(entry) }.join(",") + "]"
    when Hash then structure_string(value)
    when Proc, Method then "#fun"
    when Module then type_string(value)
    else
      return enum_string(value) if value.respond_to?(:__hx_tag)
      return stringify(value.to_string) if value.respond_to?(:to_string)

      type = value.class
      if type.respond_to?(:__hx_name)
        # A Haxe object without `toString` prints the Haxe name of its class,
        # not Ruby's default `#<Name:0x...>` text, which `to_s` of Object or
        # Kernel gives. A `to_s` from a Ruby superclass or mixin of the Haxe
        # class (`extends ruby.Pathname`) is Ruby-owned text and stays. A
        # `to_s` that a Haxe type declares comes from `@:native("to_s")`,
        # which hides `toString` from `Std.string`, as on the interpreter.
        owner = type.instance_method(:to_s).owner
        return type.__hx_name if Object <= owner || owner.respond_to?(:__hx_name)
      end

      value.to_s
    end
  end

  # Haxe Float text. A whole number has no fraction part (`1`, not `1.0`). The
  # digits are the first of 12, 15, and 18 significant digits that read back as
  # the same Float, in C `%g` form (`1e+21`, `1e-07`). Ruby `Float#to_s` gives
  # `1.0`, `1.0e+21`, `NaN`, and `Infinity`.
  def float_string(value)
    return "nan" if value.nan?
    return value.negative? ? "neg_infinity" : "infinity" if value.infinite?

    text = format("%.12g", value)
    return text if text.to_f == value

    text = format("%.15g", value)
    text.to_f == value ? text : format("%.18g", value)
  end

  # Haxe text of an anonymous structure, which is a Ruby Hash: `{a: 1, b: x}`,
  # in the order in which the fields were set. A `toString` function field
  # gives the text, as a `toString` method does for a class.
  def structure_string(value)
    # `fetch` does not run the default block of a Ruby-owned Hash.
    custom = value.fetch("toString", nil)
    return stringify(custom.call) if function_value?(custom)

    "{" + value.map { |field, entry| "#{field}: #{stringify(entry)}" }.join(", ") + "}"
  end

  # Haxe text of a Map: `[a => 1, b => 2]`.
  def map_string(data)
    "[" + data.map { |key, entry| "#{stringify(key)} => #{stringify(entry)}" }.join(", ") + "]"
  end

  # Haxe text of a type value: `Class<pack.Name>` or `Enum<pack.Name>`. A Ruby
  # class or module that has no Haxe name keeps its Ruby text.
  def type_string(type)
    return type.to_s unless haxe_named_type?(type)

    "#{type.respond_to?(:__hx_constructs) ? "Enum" : "Class"}<#{type_name_for(type)}>"
  end

  def haxe_named_type?(type)
    type.respond_to?(:__hx_name) || haxe_exception_name(type) || type.equal?(String) || type.equal?(Array) ||
      %i[Int Float_ Bool Dynamic].any? { |name| haxe_type?(type, name) }
  end

  # Haxe `+` on operands without a static type concatenates when either operand
  # is a String and adds numbers otherwise. Ruby `+` would raise for a mixed pair.
  def dynamic_add(left, right)
    return stringify(left) + stringify(right) if left.is_a?(String) || right.is_a?(String)

    left + right
  end

  # The order of two values for `a < b` and the other ordered operators when an
  # operand has no static type; the compiler emits `dynamic_compare(a, b) < 0`.
  # Ruby raises for null, a Bool, an array, and two values of different kinds.
  # Haxe finds these unordered, so NaN is the result and each operator is false.
  # A value equals itself, and false comes before true, as on the interpreter.
  # Ruby objects with an order of their own (`<=>`) keep it.
  def dynamic_compare(left, right)
    case left
    when Integer, Float, String then (left <=> right) || Float::NAN
    when true, false
      return Float::NAN unless right == true || right == false

      left == right ? 0 : (left ? 1 : -1)
    else
      return left.equal?(right) ? 0 : Float::NAN if identity_compared?(left)

      (left <=> right) || Float::NAN
    end
  end

  # Haxe `==` on operands without a deciding static type (Dynamic or a type
  # parameter). Typed code never calls this: the compiler emits `==` or
  # `equal?` directly.
  def dynamic_equal?(left, right)
    identity_compared?(left) ? left.equal?(right) : left == right
  end

  # Haxe compares arrays, structures (Ruby Hash), and enum values that carry
  # arguments by identity; Ruby `==` compares their contents. Every other
  # value keeps Ruby `==`: numbers, strings, enum constructors without
  # arguments, and Ruby objects, whose own `==` is their contract.
  def identity_compared?(value)
    case value
    when String, Numeric, NilClass, TrueClass, FalseClass then false
    when Array, Hash then true
    else value.respond_to?(:__hx_tag) && value.class.members.length > 2
    end
  end

  def enum_string(value)
    tag = enum_tag(value)
    params = enum_parameters(value)
    return tag.to_s if params.empty?

    "#{tag}(#{params.map { |param| stringify(param) }.join(",")})"
  end

  # Projects Haxe-only JSON values into data Ruby's native JSON generator can
  # encode without taking final string generation away from the standard gem.
  def json_prepare(value, replacer = nil, key = "")
    value = replacer.call(key, value) unless replacer.nil?
    return (value.finite? ? JsonFloat.new(float_string(value)) : nil) if value.is_a?(Float)
    return value if value.nil? || value == true || value == false || value.is_a?(String) || value.is_a?(Numeric)

    if value.is_a?(Array)
      return value.each_with_index.map { |entry, index| json_prepare(entry, replacer, index) }
    end
    if value.is_a?(Hash)
      return value.each_with_object({}) do |(field, entry), prepared|
        next if reflect_is_function(entry)

        name = field.to_s
        prepared[name] = json_prepare(entry, replacer, name)
      end
    end
    return enum_index(value) if value.respond_to?(:__hx_tag)
    return "<fun>" if reflect_is_function(value)

    if value.class.respond_to?(:__hx_name)
      fields = haxe_type_field_metadata?(value.class) ? instance_variable_fields(value) : type_instance_fields(value.class)
      return fields.each_with_object({}) do |field, prepared|
        entry = reflect_field(value, field)
        next if reflect_is_function(entry)

        prepared[field] = json_prepare(entry, replacer, field)
      end
    end

    value
  end

  # Raises the JSON parser error for syntax that Haxe's parser rejects but the
  # loaded json gem would accept: comments, and unknown string escapes such as
  # `\x`. json 2.20 and later reject both under the `allow_comments: false`
  # option that haxe.Json.parse passes (unknown escapes fail from json 2.17),
  # so this returns at once for them. Older json versions ignore the option,
  # skip comments as whitespace, and read `\x` as `x`.
  def json_reject_lax_syntax(text)
    # [2, 9, 1] <=> [2, 20] is -1: that json version is older than 2.20.
    @json_lax_parser = (JSON::VERSION.split(".").map(&:to_i) <=> [2, 20]).negative? if @json_lax_parser.nil?
    return unless @json_lax_parser

    # JSON reads UTF-8 and binary text as UTF-8 and transcodes other
    # encodings. In UTF-8 the bytes of `"`, `/`, and `\` stand only for those
    # characters, so a byte scan is exact and an invalid byte cannot stop it.
    source = (text.encoding == Encoding::UTF_8 || text.encoding == Encoding::BINARY ? text : text.encode(Encoding::UTF_8)).b
    # Without a `/` or an unknown escape there is nothing to find; this search
    # is much cheaper than the full scan.
    return unless source.match?(%r{/|\\[^"\\/bfnrtu]})

    match = JSON_LAX_SYNTAX.match(source)
    return if match.nil?

    offset = match.end(0) - 1
    raise JSON::ParserError, "unexpected #{source[offset] == "/" ? "comment" : "escape"} at byte #{offset}"
  end

  # Writes U+FFFD, the replacement character, for each half of a surrogate pair
  # that stands alone. JavaScript sends such a half when
  # it cuts a text inside an emoji. A Ruby String cannot hold one: json 3 raises
  # an error for the document, and json 2 returns a String that is not valid.
  def json_replace_lone_surrogates(text)
    return text unless text.is_a?(String)

    bytes_ready = text.encoding == Encoding::UTF_8 || text.encoding == Encoding::BINARY
    source = (bytes_ready ? text : text.encode(Encoding::UTF_8)).b
    # Only the left-to-right scan can tell an escaped backslash from the
    # start of a pair. Skip that scan when there are no candidate escapes.
    return text unless source.match?(/\\u[dD][89a-fA-F]/n)

    replaced = source.gsub(JSON_ESCAPE) { |escape| $~[:lone] ? "\\ufffd" : escape }
    return text if bytes_ready && replaced == source

    replaced.force_encoding(Encoding::UTF_8)
  end

  def parse_int(value)
    return nil if value.nil?

    # A `0x` prefix commits to hexadecimal: `"0x"` and `"0xg"` have no digits and
    # give nil, as in Haxe; they do not fall back to the decimal `0`.
    match = /\A[ \t\n\v\f\r]*([+-]?)(?:(?:0[xX](\h*))|([0-9]+))/.match(value.to_s)
    return nil if match.nil? || match[2] == ""

    sign = match[1] == "-" ? -1 : 1
    digits = match[2] || match[3]
    base = match[2].nil? ? 10 : 16
    sign * digits.to_i(base)
  end

  def parse_float(value)
    return Float::NAN if value.nil?

    match = /\A[ \t\n\v\f\r]*[+-]?(?:(?:[0-9]+\.[0-9]*)|(?:\.[0-9]+)|(?:[0-9]+))(?:[eE][+-]?[0-9]+)?/.match(value.to_s)
    return Float::NAN if match.nil?

    match[0].to_f
  end

  # The lines of a Ruby backtrace as structures, for `haxe.CallStack`. Ruby 3.3
  # writes "main.rb:4:in `run'" and Ruby 3.4 "main.rb:4:in 'Main.run'". `<main>`
  # is the code of a file and no method.
  def stack_frames(lines)
    lines.filter_map do |text|
      match = /\A(.*?):(\d+)(?::in [`'](?:(?:block|rescue|ensure)(?: \(\d+ levels\))? in )*(?:(.*)[.#])?([^.#]*)')?\z/.match(text)
      next if match.nil?

      method = match[4] unless match[4]&.start_with?("<")
      {"owner" => match[3], "method" => method, "file" => match[1], "line" => match[2].to_i}
    end
  end

  # The Ruby spelling of a Haxe (Perl-like) pattern. What Ruby reads differently:
  #
  # - `^` and `$` match at every line in Ruby, and in Haxe only with the `m`
  #   option. `\A` and `\Z` are the bounds of the text; `\Z`, like Haxe's `$`,
  #   also matches before one final newline.
  # - Options in the pattern: Haxe `(?s)` is Ruby `(?m)`. Haxe `(?m)` has no Ruby
  #   option: it selects the anchors here, up to the end of its group.
  # - `a(?i)b|c`: Ruby puts the whole rest in one group, `a(?i:b|c)`. Here each
  #   branch gets a group of its own.
  # - Ruby gives no number to a plain group beside a named one, so `matched(2)`
  #   of `(?<year>\d+)-(\d+)` was null. Haxe reads groups by number only, so the
  #   names go away and a reference to a name gets the number.
  #
  # Any other syntax goes to Ruby unchanged, and Ruby reports what it cannot read.
  def regexp_source(pattern, multi_line)
    return regexp_source_of_haxe(pattern, multi_line) if pattern.match?(REGEXP_FOREIGN_SYNTAX)
    return pattern if multi_line

    # Whole escapes and classes are single tokens, so only a real anchor changes.
    # A `]` that opens a class gets a backslash: Ruby warns about the bare form.
    pattern.gsub(/\\.|\[\^?\]?(?:\\.|[^\]\\])*\]|\^|\$/m) do |token|
      case token
      when "^" then "\\A"
      when "$" then "\\Z"
      else token.start_with?("[]", "[^]") ? token.sub("]", "\\]") : token
      end
    end
  end

  def regexp_source_of_haxe(pattern, multi_line)
    names = []
    extended = comment = false
    # The option groups that `(?i)` opened in the current group, and the state of
    # each group around it.
    opened = []
    outer = []
    source = pattern.gsub(REGEXP_TOKEN) do |token|
      if comment
        comment = !token.include?("\n")
        next comment ? "" : "\n"
      end
      case token
      when "^" then multi_line ? token : "\\A"
      when "$" then multi_line ? token : "\\Z"
      when "\n" then token
      when "#"
        comment = extended
        token
      when "|" then "#{")" * opened.length}|#{opened.join}"
      when ")"
        closing = ")" * (opened.length + 1)
        opened, multi_line, extended = outer.pop unless outer.empty?
        closing
      when /\A\\/ then regexp_escape_source(token, names)
      when /\A\[/ then regexp_class_source(token)
      when /\A\(\?#/ then ""
      when /\A\(\?P([=>])(\w+)/ then regexp_reference(token, $1 == ">", names.index($2)&.succ)
      when /\A\(\?([imsx]*)-?([imsx]*)([:)])\z/
        on, off, scope = $1, $2, $3
        outer.push([opened, multi_line, extended]) if scope == ":"
        opened = [] if scope == ":"
        multi_line = (multi_line || on.include?("m")) && !off.include?("m")
        extended = (extended || on.include?("x")) && !off.include?("x")
        on, off = [on, off].map { |options| options.delete("m").tr("s", "m") }
        group = "(?#{on}#{"-#{off}" unless off.empty?}:"
        next group if scope == ":"
        next "" if group == "(?:"

        opened += [group]
        group
      else
        outer.push([opened, multi_line, extended])
        opened = []
        name = token[/\A\(\?P?[<'](\w+)[>']\z/, 1]
        next token unless name || token == "("

        names.push(name)
        "("
      end
    end
    "#{source}#{"\n" if comment}#{")" * opened.length}"
  end

  # One escape of a pattern. `names` has an entry for each numbered group so far.
  def regexp_escape_source(token, names)
    case token
    when /\A\\Q(.*?)(?:\\E)?\z/m then Regexp.escape($1)
    when "\\E" then ""
    when "\\N" then "[^\\n]"
    when "\\x{" then "\\u{"
    when /\A\\([pP])([^{])\z/ then "\\#{$1}{#{$2}}"
    when /\A\\([gk])([{<']?)(-?\d+|\w+)/
      kind, quote, target = $1, $2, $3
      number = target.match?(/\A-?\d+\z/) ? target.to_i : names.index(target)&.succ
      number += names.length + 1 if number&.negative?
      # `\g<1>` runs the group again; `\g1` and `\g{1}` ask for its text.
      regexp_reference(token, kind == "g" && !["", "{"].include?(quote), number)
    else token
    end
  end

  def regexp_reference(token, call, number)
    number ? "\\#{call ? "g" : "k"}<#{number}>" : token
  end

  # One character class. Ruby reads `[` and `&&` in it as set operations, and
  # Haxe as characters: `[[(]` is an error in Ruby. A class with `&&[` stays an
  # intersection: only Ruby gives it a sense, so it was written for Ruby.
  def regexp_class_source(token)
    head = token.start_with?("[^") ? "[^" : "["
    body = token[head.length..]
    unless body.include?("&&[")
      body = body.gsub(/\\x\{|\\[pP][^{]|\\.|\[:\^?\w+:\]|\[|&&/m) do |item|
        case item
        when "[" then "\\["
        when "&&" then "&\\&"
        when "\\x{" then "\\u{"
        when /\A\\([pP])([^{])\z/ then "\\#{$1}{#{$2}}"
        else item
        end
      end
    end
    # Ruby warns about a bare `]` at the start of a class.
    "#{head}#{"\\" if body.length > 1 && body.start_with?("]")}#{body}"
  end

  # String positions and lengths count Unicode code points, the unit of Ruby
  # `String#length` and `String#[]` and of the Haxe interpreter. The helpers
  # below exist for the Haxe rules that Ruby does not share: a negative or
  # out-of-range position, an empty search text, and the split rules. See
  # docs/string-index-units.md.
  #
  # Each helper reads its receiver with `to_str` before anything else, so a
  # null String raises NoMethodError, as on the interpreter and as `upcase`
  # does. `to_s` would read nil as empty text. For a String both names are the
  # same method and return the receiver.

  def string_substr(value, position, count = nil)
    string = value.to_str
    total = string.length
    start = position.to_i
    start = [total + start, 0].max if start.negative?
    return "" if start >= total
    return string[start..] if count.nil?

    length = count.to_i
    # A negative length ends that many characters before the end.
    length = total + length - start if length.negative?
    length.positive? ? string[start, length] : ""
  end

  def string_char_at(value, position)
    string = value.to_str
    index = position.to_i
    return "" if index.negative?

    string[index] || ""
  end

  # ASCII strings answer from the byte, in constant time. For other text Ruby
  # walks to the character.
  def string_char_code_at(value, position)
    string = value.to_str
    index = position.to_i
    return nil if index.negative?
    return string.getbyte(index) if string.ascii_only?

    string[index]&.ord
  end

  # A negative start counts from the end, as on the Haxe interpreter; an empty
  # search text with a negative start gives 0 there.
  def string_index_of(value, search, start = 0)
    string = value.to_str
    needle = search.to_s
    index = start.to_i
    if index.negative?
      return 0 if needle.empty?

      index = [string.length + index, 0].max
    end
    return [index, string.length].min if needle.empty?

    string.index(needle, index) || -1
  end

  def string_last_index_of(value, search, start = nil)
    string = value.to_str
    needle = search.to_s
    index = start.nil? ? string.length : [start.to_i, string.length].min
    if index.negative?
      # Ruby would count a negative start from the end.
      return needle.empty? ? 0 : -1
    end
    return index if needle.empty?

    string.rindex(needle, index) || -1
  end

  def string_split(value, delimiter)
    string = value.to_str
    separator = delimiter.to_s
    return string.each_char.to_a if separator.empty?
    # Ruby returns [] for an empty receiver; Haxe returns one empty field.
    return [""] if string.empty?
    # Ruby treats the String " " as "split on runs of whitespace and drop
    # leading fields" (awk mode). A Regexp separator has no such mode, so Haxe's
    # literal single-space split keeps every empty field.
    return string.split(/ /, -1) if separator == " "

    string.split(separator, -1)
  end

  def string_substring(value, start_pos, end_pos = nil)
    string = value.to_str
    length = string.length
    start_index = start_pos.to_i
    finish_index = end_pos.nil? ? length : end_pos.to_i
    start_index = 0 if start_index.negative?
    finish_index = 0 if finish_index.negative?

    if start_index > finish_index
      start_index, finish_index = finish_index, start_index
    end

    start_index = length if start_index > length
    finish_index = length if finish_index > length
    string[start_index...finish_index] || ""
  end

  # Code point order, for `a < b` and the other ordered operators, which the
  # compiler emits as `string_compare(a, b) < 0`. The interpreter finds null
  # and any other value unordered, so NaN is the result when one side is nil:
  # each of `<`, `<=`, `>`, and `>=` with NaN is false. Two nils give 0.
  # String#<=> answers two Strings in one call; `to_s` reads other values,
  # such as a Symbol from Ruby code, as their text.
  def string_compare(value, other)
    (value <=> other) || (value.nil? || other.nil? ? Float::NAN : value.to_s <=> other.to_s)
  end

  # The Hash key for a Float key of an Int map: `1` for `1.0`, a value that JSON
  # gives where Haxe expects an Int. Every other Float stays as it is.
  def int_key(key)
    key.finite? && key == key.floor ? key.to_i : key
  end

  def native_iterator(values)
    NativeIterator.new(values)
  end

  # An object literal can be the `Iterable`: `{iterator: () -> ...}`.
  def iterator(values)
    if values.is_a?(Hash)
      make = hash_field(values, "iterator")
      return make.call if function_value?(make)
    end
    return values.iterator if values.respond_to?(:iterator)

    native_iterator(values)
  end

  # The receiver of a method that a structure type declares: `plugin.run(2)` on a
  # `{function run(x:Int):Int;}` is `HXRuby.method_receiver(plugin, "run").run(2)`.
  # An object has that method. An object literal is a Hash that holds a function
  # under the Haxe name `field`, and a Hash can have a Ruby method of the same
  # name, so the function gets a receiver of its own. The compiler selects this
  # helper only in a program with an object literal that fits the type.
  def method_receiver(object, field)
    return object unless object.is_a?(Hash)

    function = hash_field(object, field)
    function_value?(function) ? FunctionReceiver.new(function) : object
  end

  def string_tools_is_space(value, position)
    code = string_char_code_at(value, position)
    (code && code > 8 && code < 14) || code == 32
  end

  # As the Haxe code of `StringTools.lpad`: it reads the length of the pad text
  # first, so a nil pad fails, and an empty pad gives the text back, also nil.
  # Then it reads the length of the text, so a nil text fails.
  def string_tools_lpad(value, pad, length)
    fill = pad.to_str
    return value if fill.empty?

    out = value.to_str
    out = fill + out while out.length < length.to_i
    out
  end

  # As the Haxe code of `StringTools.rpad`: the pad rules of lpad, but the text
  # goes into a StringBuf, which adds nil as "null" and pads after it. It does
  # not call the helper behind Std.string: a String parameter holds no class
  # instance, and that helper can read the class metadata that
  # RubyReflectionReach may prune.
  def string_tools_rpad(value, pad, length)
    fill = pad.to_str
    return value if fill.empty?

    out = value.nil? ? "null" : value.to_s
    out += fill while out.length < length.to_i
    out
  end

  def string_tools_fast_code_at(value, position)
    string_char_code_at(value, position) || 0
  end

  def string_tools_is_eof(value)
    value.nil? || value == 0
  end

  def array_join(array, separator)
    array.map { |entry| stringify(entry) }.join(separator.to_s)
  end

  def key_value_iterator(value)
    return ArrayKeyValueIterator.new(value) if value.is_a?(Array)

    if value.is_a?(Hash)
      make = hash_field(value, "keyValueIterator")
      return make.call if function_value?(make)
    end
    return value.key_value_iterator if value.respond_to?(:key_value_iterator)

    raise NoMethodError, "undefined keyValueIterator for #{value.inspect}"
  end

  def array_contents_match?(expected, actual)
    return false unless expected.is_a?(Array) && actual.is_a?(Array)

    normalized_actual = actual.dup
    normalized_actual.pop while normalized_actual.length > expected.length && normalized_actual[-1].nil?
    expected == normalized_actual
  end

  def array_slice(array, position, end_position = nil)
    length = array.length
    start = normalize_array_boundary(position, length)
    finish = end_position.nil? ? length : normalize_array_boundary(end_position, length)
    return [] if start > length || finish <= start

    array[start...finish] || []
  end

  def array_sort(array, comparator)
    array.sort! { |left, right| comparator.call(left, right) }
    nil
  end

  def array_splice(array, position, remove_length)
    count = remove_length.to_i
    return [] if count.negative?

    length = array.length
    start = normalize_array_boundary(position, length)
    return [] if start > length || count.zero?

    count = [count, length - start].min
    removed = array[start, count] || []
    array.slice!(start, count)
    removed
  end

  def array_insert(array, position, value)
    length = array.length
    index = position.to_i
    index = length + index if index.negative?
    index = 0 if index.negative?
    index = length if index > length
    array.insert(index, value)
    nil
  end

  def array_remove(array, value, identity = identity_compared?(value))
    index = array_index_of(array, value, nil, identity)
    return false if index == -1

    array.delete_at(index)
    true
  end

  # The search helpers compare as Haxe `==` does. `identity` is true or false
  # when the compiler knows the static types; otherwise the needle decides,
  # once per call and not once per element (see identity_compared?).
  def array_index_of(array, value, from_index = nil, identity = identity_compared?(value))
    length = array.length
    start = from_index.nil? ? 0 : from_index.to_i
    start = length + start if start.negative?
    start = 0 if start.negative?
    return -1 if start >= length

    index = start
    if identity
      while index < length
        return index if array[index].equal?(value)

        index += 1
      end
    else
      while index < length
        return index if array[index] == value

        index += 1
      end
    end
    -1
  end

  def array_last_index_of(array, value, from_index = nil, identity = identity_compared?(value))
    length = array.length
    start = if from_index.nil?
      length - 1
    else
      raw = from_index.to_i
      raw.negative? ? length + raw : [raw, length - 1].min
    end
    return -1 if start.negative?

    index = start
    if identity
      while index >= 0
        return index if array[index].equal?(value)

        index -= 1
      end
    else
      while index >= 0
        return index if array[index] == value

        index -= 1
      end
    end
    -1
  end

  # Haxe gives null for a read at a negative index; Ruby would count from the
  # end. The compiler calls this only when it cannot prove the index is >= 0.
  # A Dynamic receiver can also be a Hash, where a negative key is a plain key.
  def array_get(array, index)
    return nil if index.is_a?(Integer) && index.negative? && array.is_a?(Array)

    array[index]
  end

  # Haxe refuses a write at a negative index; Ruby would write from the end, so
  # `array[HXRuby.array_write_index(index)] = value` raises the Haxe error. The
  # compiler passes a Dynamic receiver too: only an Array refuses the index.
  def array_write_index(index, receiver = nil)
    if index.is_a?(Integer) && index.negative? && (receiver.nil? || receiver.is_a?(Array))
      raise ::HxException.wrap("Negative array index: #{index}")
    end

    index
  end

  def array_resize(array, size)
    target = size.to_i
    if target < array.length
      array.slice!(target, array.length - target)
    else
      array << nil while array.length < target
    end
    nil
  end

  # `d.length = 1` on an Array without a static type, which Haxe refuses with one.
  def array_set_length(array, length)
    raise ArgumentError, "Invalid array length: #{length}" if length.negative?

    array_resize(array, length)
    length
  end

  def normalize_array_boundary(position, length)
    index = position.to_i
    index = length + index if index.negative?
    index.negative? ? 0 : index
  end

  def math_min(left, right)
    return Float::NAN if math_nan?(left) || math_nan?(right)

    left < right ? left : right
  end

  def math_max(left, right)
    return Float::NAN if math_nan?(left) || math_nan?(right)

    left > right ? left : right
  end

  def math_unary(method, value)
    RUBY_MATH_UNARY.fetch(method).call(value)
  rescue Math::DomainError
    Float::NAN
  end

  def math_binary(method, left, right)
    RUBY_MATH_BINARY.fetch(method).call(left, right)
  rescue Math::DomainError
    Float::NAN
  end

  # Haxe `Math.pow` is Float arithmetic. Ruby Integer exponentiation would
  # return a Rational for a negative exponent (`2**-1 == 1/2`), raise for
  # `0**-1`, and return an arbitrary-precision Integer where Haxe overflows to
  # Infinity.
  def math_pow(value, exponent)
    result = value.to_f**exponent.to_f
    result.is_a?(Complex) ? Float::NAN : result
  rescue Math::DomainError
    Float::NAN
  end

  def math_divide(left, right)
    left.to_f / right.to_f
  end

  # Haxe `%` is truncating remainder, not Ruby's floor-modulo. Float zero
  # divisors also produce NaN in Haxe instead of escaping as a Ruby exception.
  def math_remainder(left, right)
    left.remainder(right)
  rescue ZeroDivisionError, FloatDomainError
    return Float::NAN if left.is_a?(Float) || right.is_a?(Float)

    raise
  end

  def math_round(value)
    (value + 0.5).floor
  end

  def math_fround(value)
    return value if math_nan?(value) || value.infinite?

    math_round(value).to_f
  end

  def math_ffloor(value)
    return value if math_nan?(value) || value.infinite?

    value.floor.to_f
  end

  def math_fceil(value)
    return value if math_nan?(value) || value.infinite?

    value.ceil.to_f
  end

  def math_nan?(value)
    value.respond_to?(:nan?) && value.nan?
  end

  def is_of_type(value, type)
    return !value.nil? if haxe_type?(type, :Dynamic)
    return int_value?(value) if haxe_type?(type, :Int)
    return value.is_a?(Numeric) if haxe_type?(type, :Float_)
    return value == true || value == false if haxe_type?(type, :Bool)
    return value.is_a?(String) if type.equal?(String)
    return value.is_a?(Array) if type.equal?(Array)
    return value.is_a?(type) if type.is_a?(Class)
    # Haxe `Class` and `Enum` are compiled as empty modules, so no Ruby value
    # is an instance of them. A class value is any Ruby class or module but an
    # enum module; an enum value type is an enum module.
    return value.is_a?(Module) && !value.respond_to?(:__hx_constructs) if haxe_type?(type, :Class_)
    return value.is_a?(Module) && value.respond_to?(:__hx_constructs) if haxe_type?(type, :Enum)
    return value.is_a?(type) if type.is_a?(Module) && !type.respond_to?(:__hx_constructs)
    return enum_value_of?(value, type) if type.is_a?(Module)

    false
  end

  # Haxe `cast(value, Type)`: null passes, a value of the type passes, and any
  # other value throws the String "Class cast error".
  def checked_cast(value, type)
    return value if value.nil? || is_of_type(value, type)

    raise ::HxException.wrap("Class cast error")
  end

  def type_name(value)
    value.class.name || value.class.to_s
  end

  def enum_tag(value)
    value.respond_to?(:__hx_tag) ? value.__hx_tag : nil
  end

  def enum_index(value)
    value.respond_to?(:__hx_index) ? value.__hx_index : nil
  end

  def enum_parameters(value)
    return [] if value.nil? || !value.class.respond_to?(:members)

    value.class.members.reject { |name| name == :__hx_tag || name == :__hx_index }.map { |name| value.public_send(name) }
  end

  # Haxe `Type.enumEq`: the same constructor, and equal arguments. Haxe compares
  # an argument as `==` does, so an array or a structure is equal only to itself,
  # and it looks inside an argument that is an enum value. `Data#==` compares
  # contents. It never says false for two values that Haxe finds equal, so it
  # answers most calls, and only a true result needs the look at each argument.
  def enum_eq(left, right)
    return true if left.equal?(right)
    return false unless left == right
    return true unless left.respond_to?(:__hx_tag)

    left.class.members.all? do |name|
      argument = left.public_send(name)
      # `==` above has the answer for these, and most arguments are one of them.
      next true if argument.is_a?(String) || argument.is_a?(Integer)

      other = right.public_send(name)
      argument.respond_to?(:__hx_tag) ? enum_eq(argument, other) : dynamic_equal?(argument, other)
    end
  end

  def type_get_class(value)
    return nil if value.nil? || value.respond_to?(:__hx_tag)
    return String if value.is_a?(String)
    return Array if value.is_a?(Array)
    return nil if value.is_a?(Hash) || value.is_a?(Numeric) || value == true || value == false
    return nil if value.is_a?(Class) || value.is_a?(Module)

    value.class
  end

  def type_get_enum(value)
    enum_module(value)
  end

  def type_get_super_class(type)
    return nil unless type.is_a?(Class)

    parent = type.superclass
    # `haxe.Exception` is a Ruby StandardError, and has no parent in Haxe.
    parent == Object || parent == BasicObject || haxe_exception_name(type) == "haxe.Exception" ? nil : parent
  end

  def type_class_name(type)
    type_name_for(type)
  end

  def type_enum_name(type)
    type_name_for(type)
  end

  def type_resolve_class(name)
    renamed = HAXE_STD_CONSTANTS[name.to_s]
    return (Object.const_get(renamed) if Object.const_defined?(renamed, false)) if renamed

    constant = resolve_haxe_type(name)
    constant.is_a?(Class) ? constant : nil
  end

  def type_resolve_enum(name)
    constant = resolve_haxe_type(name)
    constant.is_a?(Module) && !constant.is_a?(Class) ? constant : nil
  end

  def type_create_instance(type, args)
    return nil unless type.is_a?(Class)

    type.new(*(args || []))
  end

  def type_create_empty_instance(type)
    return nil unless type.is_a?(Class)

    type.allocate
  end

  def type_create_enum(type, constructor, params = nil)
    entry = enum_constructs(type).find { |item| item[:name] == constructor.to_s }
    create_enum_from_entry(type, entry, params)
  end

  def type_create_enum_index(type, index, params = nil)
    entry = enum_constructs(type).find { |item| item[:index] == index.to_i }
    create_enum_from_entry(type, entry, params)
  end

  def type_instance_fields(_type)
    return [] unless _type.is_a?(Class)

    if haxe_type_field_metadata?(_type)
      fields = []
      current = _type
      while current.is_a?(Class) && haxe_type_field_metadata?(current)
        fields.concat(current.__hx_fields[:instance])
        current = current.superclass
      end
      return fields.uniq
    end

    _type.public_instance_methods(false).map(&:to_s).reject { |name| name.end_with?("=") }.sort
  end

  def type_class_fields(_type)
    return [] unless _type.respond_to?(:singleton_methods)

    return _type.__hx_fields[:static] if haxe_type_field_metadata?(_type)

    _type.singleton_methods(false).map(&:to_s).reject { |name| name.end_with?("=") || name.start_with?("__hx_") }.sort
  end

  def haxe_type_field_metadata?(type)
    type.respond_to?(:singleton_methods) && type.singleton_methods(false).include?(:__hx_fields)
  end

  def type_enum_constructs(type)
    enum_constructs(type).map { |item| item[:name] }
  end

  def type_all_enums(type)
    enum_constructs(type)
      .select { |item| item[:arity].zero? }
      .map { |item| type.public_send(item[:method]) }
  end

  def reflect_has_field(object, field)
    source_name = field.to_s
    return object.key?(source_name) || object.key?(source_name.to_sym) if object.is_a?(Hash)
    return false if object.nil?
    # The fields that Reflect.fields lists. A Ruby method such as `Array#size` is
    # no Haxe field, and a read of it gives null.
    return source_name == "length" if object.is_a?(String) || object.is_a?(Array)
    return false if object.is_a?(Numeric) || object == true || object == false

    return true if reflect_member?(object, reflect_member_name(object, source_name))
    return true if object.is_a?(Module) && inline_constant?(object, source_name)

    snake_name = snake_case_name(object, source_name)
    !snake_name.nil? && reflect_member?(object, snake_name)
  end

  def reflect_member?(object, name)
    (reflect_method?(object, name) && !ruby_base_method?(object, object.method(name))) || object.respond_to?(:"#{name}=") || object.instance_variable_defined?(:"@#{name}")
  end

  # Ruby gives every object methods such as `hash`, `display`, `then`, and `send`,
  # and every class `name` and `new`. They are no members of a Haxe value: an
  # object of a compiled class, a compiled type, an enum value, a number, a Bool,
  # or a function. Haxe reads null there, and code that asks `d.then != null`
  # must not find a method. An object that Ruby made keeps them.
  def ruby_base_method?(object, method)
    base = object.is_a?(Module) ? Class : Object
    return true if base <= method.owner && haxe_reflection_receiver?(object)

    case object
    when Numeric, TrueClass, FalseClass, Proc, Method then true
    when Data then Data <= method.owner && object.respond_to?(:__hx_tag)
    else false
    end
  end

  # The Ruby spelling of a Haxe field name on an object that Ruby made: `userId`
  # is the member `user_id` of a Struct or an ActiveRecord model, as it is for a
  # typed extern. The caller first looks for the exact name, which wins, and
  # then uses this name in the same way, so a read never runs a method.
  #
  # Null when only the exact name counts. A compiled Haxe object has its own
  # name metadata (reflect_member_name), and a String or an Array has the Haxe
  # members only. A name with an underscore at an edge has no other spelling:
  # the compiler's rule would turn a marker such as `__id` into `id`, and a
  # write would replace that attribute.
  def snake_case_name(object, field)
    return nil unless field.match?(/[A-Z]/) && !field.start_with?("_") && !field.end_with?("_")
    return nil if object.is_a?(String) || object.is_a?(Array) || haxe_reflection_receiver?(object)

    reflect_ruby_method_name(field)
  end

  def reflect_field(object, field)
    source_name = field.to_s
    return hash_field(object, source_name) if object.is_a?(Hash)
    return nil if object.nil?
    return array_member(object, source_name) if object.is_a?(Array)
    return string_member(object, source_name) if object.is_a?(String)

    name = reflect_member_name(object, source_name)
    ivar = :"@#{name}"
    # Most variables hold a value, so the second lookup is only for nil.
    value = object.instance_variable_get(ivar)
    return value if !value.nil? || object.instance_variable_defined?(ivar)
    return inline_constant(object, source_name) if object.is_a?(Module) && inline_constant?(object, source_name)
    unless reflect_method?(object, name)
      snake_name = snake_case_name(object, source_name)
      return snake_name && reflect_field(object, snake_name)
    end

    method = object.method(name)
    unassigned_variable?(method) || ruby_base_method?(object, method) ? nil : method
  rescue NameError
    nil
  end

  # A `static inline var` has no Ruby member: its value is in the `inline` table
  # of `__hx_fields`. A proc stands for a value that names another type.
  def inline_constant(type, field)
    value = type.__hx_fields[:inline][field]
    value.is_a?(Proc) ? value.call : value
  end

  def inline_constant?(type, field)
    type.respond_to?(:__hx_fields) && type.__hx_fields.fetch(:inline, NO_RENAMED_MEMBERS).key?(field)
  end

  # Reads a structure field whose static type is known and is no function:
  # `user.name` on a `{name:String}`. The value can be a Ruby object, and Ruby
  # has no public variables: a Struct, an OpenStruct, and an ActiveRecord model
  # give `name` with a method. `reflect_field` gives that method, as
  # Reflect.field must, so this helper calls it. An error that the method raises
  # is not a missing field and reaches the caller. A method of a compiled class
  # stays a function value, as in Haxe. Only the compiler selects this helper,
  # for a field name that the Haxe source reads: a name from data must never
  # come here, because `destroy` would run.
  def value_field(object, field)
    return hash_field(object, field) if object.is_a?(Hash)

    value = reflect_field(object, field)
    return value unless ruby_member?(object, value)

    # Every Ruby object has `freeze`, `display`, and `method`. They are no fields:
    # a Haxe object without the optional field `?freeze` must read as null.
    Object <= value.owner ? nil : value.call
  end

  # Reads a structure field that can hold any value, a function included: its
  # static type is Dynamic or a type parameter. A member of an untyped value is
  # read here too where the code needs its value: `d.count == 2`, or a known
  # type that receives `d.count`. Neither says that a Ruby method is a value, so
  # only a member that Ruby declares as data is read: one with a writer
  # (`name=`) or a Data member. Any other method is given back and not run.
  def attribute_field(object, field)
    return hash_field(object, field) if object.is_a?(Hash)

    value = reflect_field(object, field)
    return value unless value.is_a?(Method)
    # `catch (e:Dynamic) log("failed: " + e.message)`: the text of an exception
    # has no Ruby writer, but it is a value and not an action.
    return value.call if field == "message" && object.is_a?(::Exception)

    ruby_member?(object, value) && ruby_attribute?(object, value) ? value.call : value
  end

  # Reads a structure field of function type: `options.onDone` on an
  # `{onDone:Void->Void}`, and a member of an untyped value where a function type
  # is expected. The two differ from `reflect_field` for one value: a Struct
  # member that holds a function gives that function, not its Ruby accessor.
  def function_field(object, field)
    return hash_field(object, field) if object.is_a?(Hash)

    value = reflect_field(object, field)
    held_function(value) || value
  end

  # The function that `d.name(...)` calls with `count` arguments, where `d` has
  # no static type. The compiler looks it up before it evaluates the arguments,
  # as Haxe does. A member of a String or an Array keeps its own argument count:
  # `d.join()` without a separator is an error, as on the interpreter.
  def called_field(object, field, count)
    function = reflect_field(object, field) || ruby_base_function(object, field)
    # Most calls are exact, so this check comes before the full one.
    return function if function.is_a?(Proc) && function.arity == count
    return function if accepts_count?(function, count) || object.is_a?(Array) || object.is_a?(String)

    adapted_function(function, count)
  end

  # `d.freeze()` on a Haxe value. The name is no Haxe member, so the interpreter
  # raises, but 1.x calls the Ruby method and Ruby-first code can depend on it.
  def ruby_base_function(object, field)
    return nil if object.nil? || object.is_a?(Hash) || object.is_a?(Array) || object.is_a?(String)

    name = reflect_member_name(object, field)
    return nil unless reflect_method?(object, name)

    method = object.method(name)
    method if ruby_base_method?(object, method)
  end

  # The function to call with `count` arguments for the untyped value `function`.
  # The one rule for every call without a static function type:
  #
  # - Haxe gives null for an argument that the call leaves out, and Ruby raises.
  #   So a Haxe function, or any lambda, gets nil for each missing argument.
  #   A method that Ruby code defines keeps its own rule and raises.
  # - A Struct member that holds a function is a Ruby accessor without
  #   parameters. A call with arguments is meant for the function.
  # - A call with too many arguments raises, as on the interpreter.
  def callable(function, count)
    return function if function.is_a?(Proc) && function.arity == count

    accepts_count?(function, count) ? function : adapted_function(function, count)
  end

  # Also true for a value that is no function: its call then fails, or runs the
  # `call` method of a Ruby object.
  def accepts_count?(function, count)
    return true unless function.is_a?(Proc) || function.is_a?(Method)

    arity = function.arity
    # Ruby gives -n-1 for n required parameters and some optional ones; `~` gives n.
    arity.negative? ? count >= ~arity : count == arity
  end

  def adapted_function(function, count)
    required = function.arity.negative? ? ~function.arity : function.arity
    if count > required
      held = held_function(function)
      return held ? callable(held, count) : function
    end
    return function if function.is_a?(Method) ? ruby_member?(function.receiver, function) : !function.lambda?

    missing = Array.new(required - count)
    ->(*args) { function.call(*args, *missing) }
  end

  # The function behind a Ruby accessor, or nil. The accessor runs only when Ruby
  # declares the member as data, so this never runs an action.
  def held_function(function)
    return nil unless function.is_a?(Method) && function.arity.zero?

    owner = function.receiver
    return nil unless ruby_member?(owner, function) && ruby_attribute?(owner, function)

    value = function.call
    value if function_value?(value)
  end

  # A Method that `reflect_field` took from a Ruby object. The method of a
  # compiled class (or of a class value) and a Method that a variable holds are
  # Haxe function values.
  def ruby_member?(object, value)
    return false unless value.is_a?(Method) && value.receiver.equal?(object)

    !(object.is_a?(Module) ? object : value.owner).respond_to?(:__hx_name)
  end

  def ruby_attribute?(object, method)
    return false unless method.arity.zero? || method.arity == -1

    object.respond_to?(:"#{method.name}=") || (object.is_a?(Data) && object.class.members.include?(method.name))
  end

  # The accessor of a compiled variable that has no value yet: null in Haxe. A
  # `dynamic function` also has a writer, but it always has a value.
  def unassigned_variable?(method)
    owner = method.owner
    owner.respond_to?(:__hx_name) && owner.method_defined?(:"#{method.name}=") && !owner.method_defined?(:"__hx_dynamic_#{method.name}_value")
  end

  # A method that Haxe reflection finds: a public one, or a protected method
  # of a compiled Haxe object. `-D reflaxe_ruby_private_members` declares a
  # private Haxe method protected, and Haxe reflection ignores `private`. A
  # protected variable accessor has a writer and is not a method here, so an
  # unassigned private variable still reads as null. Ruby's own private
  # methods (`Kernel#system`) are never found.
  def reflect_method?(object, name)
    return true if object.respond_to?(name)

    type = object.class
    haxe_reflection_receiver?(object) && type.protected_method_defined?(name) && !type.method_defined?(:"#{name}=")
  end

  # The Haxe member of an Array that is read as a field of a value without a
  # static Array type: `dynamicValue.length`, `dynamicValue.push(item)`, or
  # `Reflect.field(array, "push")`. A method comes back as a function with the
  # Haxe behavior, the one that typed code gets from the compiler. A Ruby
  # `Method` would give the Ruby behavior: `reverse` would not change the
  # array, and `indexOf` does not exist. Any other name is null, as in Haxe.
  def array_member(array, name)
    case name
    when "length" then array.length
    when "concat" then ->(other) { array + other }
    when "contains" then ->(value) { array_index_of(array, value) != -1 }
    when "copy" then -> { array.dup }
    when "filter" then ->(callback) { array.select { |entry| callback.call(entry) } }
    when "indexOf" then ->(value, from_index = nil) { array_index_of(array, value, from_index) }
    when "insert" then ->(position, value) { array_insert(array, position, value) }
    when "iterator" then -> { native_iterator(array) }
    when "join" then ->(separator) { array_join(array, separator) }
    when "keyValueIterator" then -> { key_value_iterator(array) }
    when "lastIndexOf" then ->(value, from_index = nil) { array_last_index_of(array, value, from_index) }
    when "map" then ->(callback) { array.map { |entry| callback.call(entry) } }
    when "pop" then -> { array.pop }
    when "push" then ->(value) { array.push(value).length }
    when "remove" then ->(value) { array_remove(array, value) }
    when "resize" then ->(size) { array_resize(array, size) }
    when "reverse" then -> { array.reverse!; nil }
    when "shift" then -> { array.shift }
    when "slice" then ->(position, end_position = nil) { array_slice(array, position, end_position) }
    when "sort" then ->(comparator) { array_sort(array, comparator) }
    when "splice" then ->(position, remove_length) { array_splice(array, position, remove_length) }
    when "toString" then -> { stringify(array) }
    when "unshift" then ->(value) { array.unshift(value); nil }
    end
  end

  # The Haxe member of a String that is read as a field; see array_member.
  def string_member(string, name)
    case name
    when "length" then string.length
    when "charAt" then ->(position) { string_char_at(string, position) }
    when "charCodeAt" then ->(position) { string_char_code_at(string, position) }
    when "indexOf" then ->(search, start = 0) { string_index_of(string, search, start) }
    when "lastIndexOf" then ->(search, start = nil) { string_last_index_of(string, search, start) }
    when "split" then ->(delimiter) { string_split(string, delimiter) }
    when "substr" then ->(position, count = nil) { string_substr(string, position, count) }
    when "substring" then ->(start_pos, end_pos = nil) { string_substring(string, start_pos, end_pos) }
    when "toLowerCase" then -> { string.downcase }
    when "toString" then -> { string }
    when "toUpperCase" then -> { string.upcase }
    end
  end

  def reflect_set_field(object, field, value)
    return object[field.to_s] = value if object.is_a?(Hash)
    return value if object.nil?
    return array_set_length(object, value) if object.is_a?(Array) && field.to_s == "length"

    name = reflect_member_name(object, field.to_s)
    setter = :"#{name}="
    if object.respond_to?(setter)
      object.public_send(setter, value)
    else
      refuse_ruby_method_target(object, name) if object.is_a?(Method)
      object.instance_variable_set(:"@#{name}", value)
    end
    value
  end

  # A field write that reached a method of a Ruby object and not its value:
  # `var i = d.inner; i.name = x`, where `d.inner` reads as a method, or
  # `d.profile.name = x`, where Ruby computes `profile`. The variable would land
  # on the Method and the write would be lost. The interpreter refuses a field
  # of any function. Here a method of a Haxe object, a member of a String or an
  # Array, and a lambda still keep such a field, because earlier 1.x releases
  # stored it and gave it back.
  def refuse_ruby_method_target(method, field)
    owner = method.receiver
    return if owner.is_a?(String) || owner.is_a?(Array) || !ruby_member?(owner, method)

    raise NoMethodError, "Cannot set field #{field} of the Ruby method #{method.name}: the method did not run. " \
      "Call it, or read it through a structure type, to get its value"
  end

  # A compiled `object.field = value` on a structure-typed value. A write through
  # null is an error on every Haxe target; only Reflect.setField ignores it.
  #
  # A Hash always gets the String key. When Ruby code made the Hash with a
  # Symbol key for the field, that key gets the value too: else Ruby code would
  # still read the old value there. Reflect.setField writes the String key only,
  # because its name can come from input.
  def set_field(object, field, value)
    if object.is_a?(Hash)
      object[field] = value
      symbol = field.to_sym
      object[symbol] = value if object.key?(symbol)
      return value
    end
    raise NoMethodError, "Null access: cannot set field #{field} of nil" if object.nil?

    refuse_core_value_target(object, field) if object.is_a?(Array) || object.is_a?(String)
    reflect_set_field(object, written_name(object, field), value)
  end

  # `d.foo = 1` where `d` holds an Array or a String. Neither has such a field,
  # every later read of it gives null, and the interpreter refuses the write.
  # `length` of an Array and a writer of a Ruby subclass are real. The name of
  # Reflect.setField can come from data, so that call stays quiet.
  def refuse_core_value_target(object, field)
    return if (field == "length" && object.is_a?(Array)) || object.respond_to?(:"#{field}=")

    raise NoMethodError, "Cannot set field #{field} of #{object.is_a?(Array) ? "an Array" : "a String"}: the value has no such field"
  end

  # The name that a write in Haxe source uses: `user.userId = 1` on a Ruby object
  # that has only `user_id` writes that member. Reflect.setField and
  # Reflect.deleteField keep the exact name: their name can come from input, and
  # a check for `is_admin` must not miss `isAdmin`.
  def written_name(object, field)
    snake_name = snake_case_name(object, field)
    return field if snake_name.nil? || reflect_member?(object, field) || !reflect_member?(object, snake_name)

    snake_name
  end

  def reflect_get_property(object, field)
    getter = reflect_accessor_name(object, "get_", field)
    return object.__send__(getter) if !object.is_a?(Hash) && !object.nil? && reflect_method?(object, getter)

    reflect_field(object, field)
  end

  def reflect_set_property(object, field, value)
    setter = reflect_accessor_name(object, "set_", field)
    if !object.is_a?(Hash) && !object.nil? && reflect_method?(object, setter)
      object.__send__(setter, value)
    else
      reflect_set_field(object, field, value)
    end
    value
  end

  # The Ruby name of the Haxe accessor `get_<field>` or `set_<field>`. A member
  # that `__hx_ruby_names` lists keeps its Ruby name in the accessor: the field
  # `_v` next to the property `v` is `_v`, and its accessor would be `get__v`.
  # The default conversion gives `get_v`, the getter of the property `v`.
  def reflect_accessor_name(object, prefix, field)
    source_name = field.to_s
    renamed = haxe_reflection_receiver?(object) ? reflect_renamed_members(object) : {}
    return "#{prefix}#{renamed[source_name]}" if renamed.key?(source_name) && !renamed.key?("#{prefix}#{source_name}")

    reflect_member_name(object, "#{prefix}#{source_name}")
  end

  def reflect_call_method(_object, function, args)
    return nil unless function_value?(function)

    args ||= []
    callable(function, args.length).call(*args)
  end

  def reflect_fields(object)
    return [] if object.nil?
    # A structure keeps the order in which its fields were set, as in JavaScript,
    # so shared code reads the same order in the browser and on the server.
    return object.keys.map(&:to_s).uniq if object.is_a?(Hash)
    # A compiled class lists its static members by Haxe name. Its Ruby methods
    # would add `new`, `superclass`, and each method of a reopened Ruby module.
    return type_class_fields(object).sort if object.is_a?(Module) && haxe_type_field_metadata?(object)
    # A String or an Array has one Haxe field. Other Ruby core values have none:
    # their Ruby methods are not Haxe fields.
    return ["length"] if object.is_a?(String) || object.is_a?(Array)
    return [] if object.is_a?(Numeric) || object == true || object == false || function_value?(object)
    return instance_variable_fields(object).sort if haxe_type_field_metadata?(object.class)

    names = object.public_methods(false).map(&:to_s).reject { |name| name.end_with?("=") || name.start_with?("__hx_") }
    names.concat(object.instance_variables.map { |ivar| ivar.to_s.delete_prefix("@") })
    haxe_names = reflect_renamed_members(object).invert
    names.map { |name| haxe_names.fetch(name, name) }.uniq.sort
  end

  # The variables of a compiled class instance, by Haxe name. A variable has a
  # Ruby writer (`attr_accessor`, or the writer of a `dynamic function`) or a
  # set instance variable; a method has neither, so `over` and `to_string` are
  # not listed. A variable that was never assigned is listed, as in Haxe.
  def instance_variable_fields(object)
    type_instance_fields(object.class).select do |field|
      name = reflect_member_name(object, field)
      object.respond_to?(:"#{name}=", true) || object.instance_variable_defined?(:"@#{name}")
    end
  end

  def reflect_is_function(value)
    function_value?(value)
  end

  # A Haxe function value is a Proc or a Method. `respond_to?(:call)` is not
  # used: a compiled Haxe object may declare its own method named `call`.
  def function_value?(value)
    value.is_a?(Proc) || value.is_a?(Method)
  end

  # Haxe leaves a comparison with one null side unspecified. The interpreter
  # gives -1 for it, whichever side is null, and so does this helper.
  def reflect_compare(left, right)
    return 0 if left.nil? && right.nil?
    return -1 if left.nil? || right.nil?
    # Two arrays, structures, or enum values with the same contents are not equal
    # in Haxe, so the answer is not 0: a map would find the wrong key.
    return 0 if left == right && (left.equal?(right) || !identity_compared?(left))

    compared = left <=> right if left.respond_to?(:<=>)
    return compared unless compared.nil? || compared == 0

    left.object_id < right.object_id ? -1 : 1
  end

  # Haxe finds two method values of one member of one receiver equal. A Ruby
  # Method compares that way; a lambda from method_value compares by the
  # receiver and member that it keeps.
  def reflect_compare_methods(left, right)
    return false if left.nil? || right.nil?
    return true if left == right

    left_member = method_value_member(left)
    right_member = method_value_member(right)
    !left_member.nil? && !right_member.nil? && left_member[0].equal?(right_member[0]) && left_member[1] == right_member[1]
  end

  # The method value of a String or Array member whose call has no Ruby method
  # of the same meaning (`s.charAt`, `a.push`) is a lambda around that call.
  # Two such lambdas are different objects, so the lambda keeps its receiver
  # (nil for a static function) and its member name for
  # reflect_compare_methods. Returns the lambda.
  def method_value(receiver, member, value)
    value.instance_variable_set(:@hx_method_value_member, [receiver, member])
    value
  end

  def method_value_member(value)
    value.instance_variable_get(:@hx_method_value_member) if value.is_a?(Proc)
  end

  def reflect_is_object(value)
    return false if value.nil? || value == true || value == false
    return false if value.is_a?(Numeric) || value.respond_to?(:__hx_tag)

    value.is_a?(Hash) || value.is_a?(Array) || value.is_a?(Class) || value.is_a?(Module) || !reflect_is_function(value)
  end

  def reflect_is_enum_value(value)
    !value.nil? && value.respond_to?(:__hx_tag)
  end

  def reflect_delete_field(object, field)
    source_name = field.to_s
    if object.is_a?(Hash)
      # A Hash from Ruby code can hold both keys. They are one Haxe field, so
      # both go: the other value must not stay behind as the field.
      symbol = symbol_key(object, source_name)
      object.delete(symbol) if symbol
      return !symbol.nil? unless object.key?(source_name)

      object.delete(source_name)
      return true
    end
    return false if object.nil?

    name = reflect_member_name(object, source_name)
    ivar = :"@#{name}"
    if object.instance_variable_defined?(ivar)
      object.remove_instance_variable(ivar)
      return true
    end
    false
  end

  def reflect_copy(object)
    return nil if object.nil?
    return object.dup if object.is_a?(Hash)

    copy = {}
    reflect_fields(object).each { |field| copy[field] = reflect_field(object, field) }
    copy
  end

  def reflect_make_var_args(function)
    ->(*args) { function.call(args) }
  end

  def reflect_member_name(object, field)
    source_name = field.to_s
    return source_name unless haxe_reflection_receiver?(object)

    # Each access by name runs this, so it calls the two methods below only when
    # a class renames a member and when a name is new.
    owner = object.is_a?(Module) ? object : object.class
    renamed = owner.respond_to?(:__hx_ruby_names) && reflect_renamed_members(object)[source_name]
    renamed || HXRuby.instance_variable_get(:@ruby_method_names)[source_name] || reflect_ruby_method_name(source_name)
  end

  # A compiled class lists, in `__hx_ruby_names`, the members whose Ruby name
  # is not what `reflect_ruby_method_name` computes: a name Ruby reserves
  # (`hash` is `hash_`) or two members that would share one name (`_x`, `x`).
  def reflect_renamed_members(object)
    owner = object.is_a?(Module) ? object : object.class
    return NO_RENAMED_MEMBERS unless owner.respond_to?(:__hx_ruby_names)

    owner.__hx_ruby_names[object.is_a?(Module) ? :static : :instance]
  end

  # The class answers first: most values that Haxe code reaches by name are
  # objects, and only a class value answers itself.
  def haxe_reflection_receiver?(object)
    object.class.respond_to?(:__hx_name) || object.respond_to?(:__hx_name)
  end

  # Mirrors RubyNaming.toMethodName for dynamic strings crossing Reflect's
  # Haxe-owned object boundary, and for a member of a Ruby object that has no
  # member with the exact name (snake_case_name). Hash keys stay exact.
  #
  # The conversion takes longer than the rest of a field access, so the names
  # are kept. The table is never changed, only replaced, so every thread reads
  # a complete one; two threads that replace it together lose one entry, which
  # is computed again. A full table starts again empty.
  def reflect_ruby_method_name(name)
    source = name.to_s
    names = HXRuby.instance_variable_get(:@ruby_method_names)
    names[source] || begin
      converted = convert_ruby_method_name(source).freeze
      names = {} if names.size >= RUBY_METHOD_NAME_LIMIT
      HXRuby.instance_variable_set(:@ruby_method_names, names.merge(source => converted).freeze)
      converted
    end
  end

  def convert_ruby_method_name(name)
    source = name.delete("`")
    return "initialize" if source == "new"

    snake = source
      .gsub(/([A-Z]+)([A-Z][a-z])/, '\\1_\\2')
      .gsub(/([a-z0-9])([A-Z])/, '\\1_\\2')
      .downcase
    identifier = snake
      .gsub(/[^a-z0-9_]/, "_")
      .gsub(/_+/, "_")
      .sub(/\A_+/, "")
      .sub(/_+\z/, "")
    identifier = "hx_method" if identifier.empty?
    identifier = "hx_#{identifier}" if identifier.match?(/\A[0-9]/)
    RUBY_RESERVED_METHOD_NAMES.include?(identifier) ? "#{identifier}_" : identifier
  end

  def typeof(value)
    return ValueType.t_null if value.nil?
    return ValueType.t_bool if value == true || value == false
    return ValueType.t_int if value.is_a?(Integer)
    return ValueType.t_float if value.is_a?(Numeric)
    return ValueType.t_function if function_value?(value)
    return ValueType.t_class(type_get_class(value)) if type_get_class(value)
    return ValueType.t_enum(type_get_enum(value)) if type_get_enum(value)

    ValueType.t_object
  end

  def hash_field(hash, name)
    return hash[name] if hash.key?(name)

    symbol = name.to_sym
    hash.key?(symbol) ? hash[symbol] : nil
  end

  # The Symbol key of a field, or null when the Hash does not have it. A name
  # with invalid bytes has no Symbol: `to_sym` would raise.
  def symbol_key(hash, name)
    return nil unless name.valid_encoding?

    symbol = name.to_sym
    symbol if hash.key?(symbol)
  end

  def haxe_type?(type, name)
    Object.const_defined?(name, false) && type.equal?(Object.const_get(name, false))
  end

  # Haxe Int is not wrapped on Ruby, so an Integer of any size is an Int. A
  # Float is an Int when it is finite, has no fraction, and fits in 32 bits.
  def int_value?(value)
    return true if value.is_a?(Integer)

    value.is_a?(Float) && value.finite? && value == value.floor && INT32_RANGE.cover?(value)
  end

  def enum_value_of?(value, type)
    return false if value.nil? || type.name.nil? || !value.respond_to?(:__hx_tag)

    class_name = value.class.name
    !class_name.nil? && class_name.start_with?("#{type.name}::")
  end

  def enum_module(value)
    return nil if value.nil? || !value.respond_to?(:__hx_tag)

    class_name = value.class.name
    return nil if class_name.nil? || !class_name.include?("::")

    resolve_constant_path(class_name.split("::")[0...-1])
  end

  def type_name_for(type)
    return nil if type.nil?
    return "String" if type.equal?(String)
    return "Array" if type.equal?(Array)
    return "Int" if haxe_type?(type, :Int)
    return "Float" if haxe_type?(type, :Float_)
    return "Bool" if haxe_type?(type, :Bool)
    return type.__hx_name if type.respond_to?(:__hx_name)

    haxe_exception_name(type) || type.name&.gsub("::", ".")
  end

  # The classes in hx_exception.rb are hand-written Ruby and have no `__hx_name`:
  # `ruby_member?` tells a Ruby object from a compiled one by that method, and a
  # structure type reads `message` of an exception as a Ruby member.
  def haxe_exception_name(type)
    return nil unless defined?(::HxException)
    return "haxe.Exception" if type.equal?(::HxException)

    "haxe.ValueException" if type.equal?(::HxValueException)
  end

  def resolve_haxe_constant(name)
    return nil if name.nil?

    resolve_constant_path(name.to_s.split(".").map { |part| haxe_constant_part(part) })
  end

  # The Ruby constant of the Haxe type `name`. Some constants are not spelled
  # like the Haxe name: `_Dog.Animal` is `Dog::Animal`, or `DogPrivate::Animal`
  # when `Dog` extends it; `Queue` is `Queue_`; `Foo_Bar` is `FooBar`. Such a
  # constant counts only when the type has that Haxe name. The first lookup
  # keeps its answer when there is no such type.
  def resolve_haxe_type(name)
    constant = resolve_haxe_constant(name)
    return constant if name.nil? || haxe_type_named?(constant, name)

    root = resolve_constant_path(self.name.split("::")[0...-1])
    renamed_haxe_type(root, name.to_s.split("."), name) || constant
  end

  def renamed_haxe_type(scope, parts, name)
    return (scope if haxe_type_named?(scope, name)) if parts.empty?

    base = parts[0].split("_").map { |word| haxe_constant_part(word) }.join
    names = [base, "#{base}_"]
    names.push("#{base}Private", "#{base}PrivatePrivate") if parts[0].start_with?("_")
    names.each do |part|
      child = resolve_constant_path([part], scope) unless base.empty?
      found = child.is_a?(Module) ? renamed_haxe_type(child, parts[1..], name) : nil
      return found if found
    end
    nil
  end

  def haxe_type_named?(type, name)
    type.respond_to?(:__hx_name) && type.__hx_name == name.to_s
  end

  def resolve_constant_path(parts, scope = Object)
    parts.reduce(scope) do |parent, part|
      return nil unless parent.const_defined?(part, false)

      parent.const_get(part, false)
    end
  rescue NameError
    nil
  end

  def haxe_constant_part(part)
    return part if part.nil? || part.empty?

    part[0].upcase + part[1..]
  end

  def enum_constructs(type)
    return [] unless type.respond_to?(:__hx_constructs)

    type.__hx_constructs
  end

  def create_enum_from_entry(type, entry, params)
    return nil if type.nil? || entry.nil?

    type.public_send(entry[:method], *(params || []))
  end
end
