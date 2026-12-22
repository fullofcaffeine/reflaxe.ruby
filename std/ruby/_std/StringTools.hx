package;

@:rubyRequire("uri")
@:rubyRequire("uri")
class StringTools {
	public static function htmlEscape(s:String, ?quotes:Bool = false):String {
		return quotes ? untyped __ruby__("{0}.to_s.gsub('&', '&amp;').gsub('<', '&lt;').gsub('>', '&gt;').gsub(34.chr, '&quot;').gsub(39.chr, '&#039;')",
			s) : untyped __ruby__("{0}.to_s.gsub('&', '&amp;').gsub('<', '&lt;').gsub('>', '&gt;')", s);
	}

	public static function htmlUnescape(s:String):String {
		return untyped __ruby__("{0}.to_s.gsub('&lt;', '<').gsub('&gt;', '>').gsub('&quot;', 34.chr).gsub('&#039;', 39.chr).gsub('&amp;', '&')", s);
	}

	public static function contains(s:String, value:String):Bool {
		return s.indexOf(value) != -1;
	}

	public static function startsWith(s:String, start:String):Bool {
		return s.length >= start.length && s.substr(0, start.length) == start;
	}

	public static function endsWith(s:String, end:String):Bool {
		var start = s.length - end.length;
		return start >= 0 && s.substr(start, end.length) == end;
	}

	// The compiler lowering replaces the direct call below, so a method value
	// and a direct call share one runtime helper. A position outside the string
	// gives false.
	public static function isSpace(s:String, pos:Int):Bool {
		return StringTools.isSpace(s, pos);
	}

	// Each direct call below is replaced by the compiler lowering
	// (RubyStringLowering.trim), so a method value and a direct call share one
	// decision: Ruby `strip`/`lstrip`/`rstrip` in `ruby_first`, the exact Haxe
	// character set in `portable`. See docs/profiles.md.
	public static function ltrim(s:String):String {
		return StringTools.ltrim(s);
	}

	public static function rtrim(s:String):String {
		return StringTools.rtrim(s);
	}

	public static function trim(s:String):String {
		return StringTools.trim(s);
	}

	// The compiler lowering replaces the direct calls below, so a method value
	// and a direct call share one runtime helper. As on the interpreter, a null
	// pad text fails and an empty one gives the text back; lpad fails on a null
	// text, and rpad pads the text "null".
	public static function lpad(s:String, c:String, length:Int):String {
		return StringTools.lpad(s, c, length);
	}

	public static function rpad(s:String, c:String, length:Int):String {
		return StringTools.rpad(s, c, length);
	}

	public static function replace(s:String, sub:String, by:String):String {
		return
			untyped __ruby__("(begin string = {0}.to_s; needle = {1}.to_s; by = {2}.to_s; if needle.empty?; by.empty? ? string : string.each_char.to_a.join(by); else string.gsub(needle) { by }; end end)",
			s, sub, by);
	}

	public static function hex(n:Int, ?digits:Int):String {
		return
			untyped __ruby__("(->(value, digits) { out = (value.to_i & 0xffffffff).to_s(16).upcase; digits.nil? ? out : out.rjust(digits.to_i, '0') }).call({0}, {1})",
				n,
			digits);
	}

	// The direct calls in urlEncode and urlDecode are replaced by the compiler
	// lowerings (RubyStringLowering.urlEncode and urlDecode), so a method value
	// and a direct call share one decision: a space is `%20` and `*` is `%2A`;
	// a malformed `%` is dropped. Both are as on the interpreter.
	public static function urlEncode(s:String):String {
		return StringTools.urlEncode(s);
	}

	public static function urlDecode(s:String):String {
		return StringTools.urlDecode(s);
	}

	// The compiler lowering replaces the direct call below, so a method value
	// and a direct call share one runtime helper. Positions count code points
	// (docs/string-index-units.md). A position outside the string gives 0.
	public static function fastCodeAt(s:String, index:Int):Int {
		return StringTools.fastCodeAt(s, index);
	}

	public static inline function unsafeCodeAt(s:String, index:Int):Int {
		return fastCodeAt(s, index);
	}

	public static function isEof(c:Null<Int>):Bool {
		return c == null || c == 0;
	}

	// The compiler lowering replaces the direct calls below with HXRuby runtime
	// iterators over `String#codepoints`, so generated code keeps the Haxe
	// has_next/next_ loop shape.
	public static function iterator(s:String):Iterator<Int> {
		return StringTools.iterator(s);
	}

	public static function keyValueIterator(s:String):KeyValueIterator<Int, Int> {
		return StringTools.keyValueIterator(s);
	}

	// Haxe defines `utf16` for every custom target and a macro cannot remove
	// the define, so the upstream `UnicodeString`, `StringIteratorUnicode`, and
	// `StringKeyValueIteratorUnicode` compile their UTF-16 branches. Those
	// branches read through these two private members (`@:access(StringTools)`)
	// and skip one more position after a code that is at least
	// `MIN_SURROGATE_CODE_POINT`.
	//
	// A position on this target is one code point (docs/string-index-units.md).
	// `utf16CodePointAt` therefore returns the code at the position, and the
	// limit is one past the last Unicode code point, so no position is skipped.
	static inline var MIN_SURROGATE_CODE_POINT = 0x110000;

	static inline function utf16CodePointAt(s:String, index:Int):Int {
		return fastCodeAt(s, index);
	}
}
