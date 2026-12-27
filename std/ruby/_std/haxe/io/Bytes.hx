package haxe.io;

/**
	Ruby-backed `haxe.io.Bytes`.

	The byte store is an `Array<Int>`, which is also `haxe.io.BytesData`: `getData`
	gives the store itself, `ofData` takes one, and code of the 1.x line reads it as
	an ordinary array. Block operations and Floats go through Ruby's `Array#pack`,
	`String#unpack1`, `Array#fill`, and slice assignment.

	A position out of range follows the Haxe interpreter: `get` gives null, `set`
	does nothing, and every method that works on more than one byte throws
	`Error.OutsideBounds`. Haxe leaves some of these results open; a wrong number
	or a store that grows would hide the mistake.

	Text crosses this class as UTF-8, as on the other Haxe targets: `ofString`
	stores the UTF-8 bytes of the string (not one entry per character), and
	`getString`/`toString` decode UTF-8 bytes back to a string. `Base64`, `Md5`,
	`Sha1`, `BytesBuffer`, `Input`, and `Output` depend on that. The `encoding`
	argument changes nothing: `Encoding.RawNative` is the form that the platform
	has in memory, and a Haxe string in Ruby is UTF-8, as on the interpreter.
**/
class Bytes {
	public var length(default, null):Int;

	final data:BytesData;

	public function new(length:Int, data:BytesData) {
		this.length = length;
		this.data = data;
	}

	public static function alloc(length:Int):Bytes {
		return new Bytes(length, untyped __ruby__("Array.new({0}, 0)", length));
	}

	public static function ofString(value:String, ?encoding:Encoding):Bytes {
		// `String#bytes` gives the stored bytes: the UTF-8 encoding of a Haxe
		// string, or the raw bytes of a binary Ruby string such as Zlib output.
		var data:BytesData = untyped __ruby__("{0}.bytes", value);
		return new Bytes(data.length, data);
	}

	/** Bytes over `data` itself: a write to one is a write to the other. **/
	public static function ofData(data:BytesData):Bytes {
		return new Bytes(data.length, data);
	}

	/** The bytes of a text of hex digits, two for each byte. Each other character is read as in the Haxe std, which does not check it. **/
	public static function ofHex(s:String):Bytes {
		if (s.length & 1 != 0) {
			throw "Not a hex string (odd number of digits)";
		}
		function digit(index:Int):Int {
			var code = StringTools.fastCodeAt(s, index);
			return (code & 0xF) + ((code & 0x40) >> 6) * 9;
		}
		var length = s.length >> 1;
		return new Bytes(length, [for (i in 0...length) ((digit(i * 2) << 4) | digit(i * 2 + 1)) & 0xff]);
	}

	/** The byte at `pos`, or null out of range. The mask is for a store that other code filled with larger numbers. **/
	public function get(pos:Int):Int {
		return untyped __ruby__("{1} < 0 ? nil : {0}[{1}]&.&(0xff)", data, pos);
	}

	public function getData():BytesData {
		return data;
	}

	public static function fastGet(data:BytesData, pos:Int):Int {
		return untyped __ruby__("{1} < 0 ? nil : {0}[{1}]&.&(0xff)", data, pos);
	}

	public function set(pos:Int, value:Int):Void {
		if (pos >= 0 && pos < length) {
			untyped __ruby__("{0}[{1}] = {2} & 0xff", data, pos, value);
		}
	}

	/** Copies `len` bytes of `src`. The two ranges can overlap: Ruby takes the slice before it writes. **/
	public function blit(pos:Int, src:Bytes, srcpos:Int, len:Int):Void {
		checkRange(pos, len);
		src.checkRange(srcpos, len);
		untyped __ruby__("{0}[{1}, {4}] = {2}[{3}, {4}]", data, pos, src.data, srcpos, len);
	}

	public function fill(pos:Int, len:Int, value:Int):Void {
		checkRange(pos, len);
		untyped __ruby__("{0}.fill({1} & 0xff, {2}, {3})", data, value, pos, len);
	}

	public function sub(pos:Int, len:Int):Bytes {
		checkRange(pos, len);
		return new Bytes(len, untyped __ruby__("{0}[{1}, {2}]", data, pos, len));
	}

	/** Orders by the first different byte, then by length, as the implementations of the other Haxe targets do. **/
	public function compare(other:Bytes):Int {
		return untyped __ruby__("{0}.pack('C*') <=> {1}.pack('C*')", data, other.data);
	}

	public function getString(pos:Int, len:Int, ?encoding:Encoding):String {
		checkRange(pos, len);
		return decode(untyped __ruby__("{0}[{1}, {2}]", data, pos, len));
	}

	@:deprecated("readString is deprecated, use getString instead")
	@:noCompletion
	public inline function readString(pos:Int, len:Int):String {
		return getString(pos, len);
	}

	public function getUInt16(pos:Int):Int {
		checkRange(pos, 2);
		return get(pos) | (get(pos + 1) << 8);
	}

	public function setUInt16(pos:Int, v:Int):Void {
		checkRange(pos, 2);
		set(pos, v);
		set(pos + 1, v >> 8);
	}

	/** Four shifts take half the time of a slice with `pack` and `unpack1`. The exclusive or and the subtraction give the sign. **/
	public function getInt32(pos:Int):Int {
		checkRange(pos, 4);
		return
			untyped __ruby__("(({0}[{1}] & 0xff | ({0}[{1} + 1] & 0xff) << 8 | ({0}[{1} + 2] & 0xff) << 16 | ({0}[{1} + 3] & 0xff) << 24) ^ 0x80000000) - 0x80000000",
				data,
			pos);
	}

	public function setInt32(pos:Int, v:Int):Void {
		checkRange(pos, 4);
		untyped __ruby__("{0}[{1}, 4] = [{2} & 0xffffffff].pack('L<').bytes", data, pos, v);
	}

	public function getInt64(pos:Int):haxe.Int64 {
		checkRange(pos, 8);
		return haxe.Int64.make(getInt32(pos + 4), getInt32(pos));
	}

	public function setInt64(pos:Int, v:haxe.Int64):Void {
		checkRange(pos, 8);
		setInt32(pos, v.low);
		setInt32(pos + 4, v.high);
	}

	public function getFloat(pos:Int):Float {
		checkRange(pos, 4);
		return untyped __ruby__("{0}[{1}, 4].pack('C*').unpack1('e')", data, pos);
	}

	public function setFloat(pos:Int, v:Float):Void {
		checkRange(pos, 4);
		untyped __ruby__("{0}[{1}, 4] = [{2}].pack('e').bytes", data, pos, v);
	}

	public function getDouble(pos:Int):Float {
		checkRange(pos, 8);
		return untyped __ruby__("{0}[{1}, 8].pack('C*').unpack1('E')", data, pos);
	}

	public function setDouble(pos:Int, v:Float):Void {
		checkRange(pos, 8);
		untyped __ruby__("{0}[{1}, 8] = [{2}].pack('E').bytes", data, pos, v);
	}

	public function toHex():String {
		return untyped __ruby__("{0}.pack('C*').unpack1('H*').force_encoding(Encoding::UTF_8)", data);
	}

	public function toString():String {
		return decode(data);
	}

	/** Inline, because it is a large part of the time that one number takes. **/
	inline function checkRange(pos:Int, len:Int):Void {
		if (pos < 0 || len < 0 || pos + len > length) {
			throw Error.OutsideBounds;
		}
	}

	/**
		Decodes UTF-8 bytes to a string. A byte sequence that is not valid UTF-8
		becomes U+FFFD, as on the JavaScript target; an invalid Ruby string would
		raise later in an unrelated String operation.
	**/
	static function decode(bytes:BytesData):String {
		return untyped __ruby__("{0}.pack('C*').force_encoding(Encoding::UTF_8).scrub", bytes);
	}
}
