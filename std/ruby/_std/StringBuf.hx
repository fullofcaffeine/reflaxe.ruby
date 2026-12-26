package;

/**
	Ruby implementation of Haxe `StringBuf` backed by one mutable Ruby `String`.

	Why this override exists: the upstream class is all `inline` and keeps an
	immutable Haxe `String` field, so every append lowered to `b = (b + x)`.
	Ruby copies the whole left operand for `+`, which made a loop of appends
	cost the square of the output size. `String#<<` appends in place in
	amortized constant time.

	The methods are deliberately not `inline`: an inlined body would turn the
	buffer back into a plain local and lose the mutable receiver.

	Contract kept from the Haxe API:

	- `add(x)` appends `Std.string(x)`, so `null` appends `"null"`.
	- `addChar(c)` appends `String.fromCharCode(c)`.
	- `addSub(s, pos, len)` appends `s.substr(pos, len)`.
	- `length` equals `toString().length`.
	- `toString()` returns a value that later appends do not change. Ruby `dup`
	  shares the bytes until the next append, so the copy is cheap.
**/
class StringBuf {
	/**
		The mutable Ruby buffer. It is typed `String` for Haxe, but it must never
		leave this class: Haxe code treats every `String` as immutable.
	**/
	var buffer:String;

	public var length(get, never):Int;

	public function new() {
		// `+""` gives a fresh, unfrozen UTF-8 String with or without the
		// `frozen_string_literal` magic comment.
		buffer = untyped __ruby__("+\"\"");
	}

	function get_length():Int {
		return buffer.length;
	}

	// `<<` is the in-place Ruby append. These three methods are the only code
	// that mutates the buffer.

	public function add<T>(x:T):Void {
		untyped __ruby__("{0} << {1}", buffer, Std.string(x));
	}

	/** Ruby appends an Integer as a code point. `Integer` also takes the 65.0 of a JSON text, and raises for null. **/
	public function addChar(c:Int):Void {
		untyped __ruby__("{0} << Integer({1})", buffer, c);
	}

	public function addSub(s:String, pos:Int, ?len:Int):Void {
		untyped __ruby__("{0} << {1}", buffer, len == null ? s.substr(pos) : s.substr(pos, len));
	}

	public function toString():String {
		return untyped __ruby__("{0}.dup", buffer);
	}
}
