package haxe.io;

/**
	Ruby-backed subset of `haxe.io.Bytes`.

	The byte store is intentionally modeled as an `Array<Int>` so ordinary Haxe
	std code such as `BytesBuffer` can compile first and Ruby-specific binary
	read helpers can delegate to Ruby's native `Array#pack`/`String#unpack1`.

	Text crosses this class as UTF-8, as on the other Haxe targets: `ofString`
	stores the UTF-8 bytes of the string (not one entry per character), and
	`getString`/`toString` decode UTF-8 bytes back to a string. `Base64`, `Md5`,
	`Sha1`, `BytesBuffer`, `Input`, and `Output` depend on that. The `encoding`
	argument is accepted for source compatibility; only UTF-8 is implemented.
**/
class Bytes {
	public var length(default, null):Int;

	final data:Array<Int>;

	public function new(length:Int, data:Array<Int>) {
		this.length = length;
		this.data = data;
	}

	public static function alloc(length:Int):Bytes {
		return new Bytes(length, [for (_ in 0...length) 0]);
	}

	public static function ofString(value:String, ?encoding:Encoding):Bytes {
		// `String#bytes` gives the stored bytes: the UTF-8 encoding of a Haxe
		// string, or the raw bytes of a binary Ruby string such as Zlib output.
		var data:Array<Int> = untyped __ruby__("{0}.bytes", value);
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

	public function get(pos:Int):Int {
		return data[pos] & 0xff;
	}

	public function getData():Array<Int> {
		return data;
	}

	public static function fastGet(data:Array<Int>, pos:Int):Int {
		return data[pos] & 0xff;
	}

	public function set(pos:Int, value:Int):Void {
		data[pos] = value & 0xff;
	}

	public function blit(pos:Int, src:Bytes, srcpos:Int, len:Int):Void {
		for (i in 0...len) {
			set(pos + i, src.get(srcpos + i));
		}
	}

	public function sub(pos:Int, len:Int):Bytes {
		return new Bytes(len, [for (i in 0...len) get(pos + i)]);
	}

	public function getString(pos:Int, len:Int, ?encoding:Encoding):String {
		if (pos < 0 || len < 0 || pos + len > length) {
			throw Error.OutsideBounds;
		}
		return decode(data.slice(pos, pos + len));
	}

	public function getInt32(pos:Int):Int {
		return untyped __ruby__("{0}.slice({1}, 4).pack('C*').unpack1('l<')", data, pos);
	}

	public function getInt64(pos:Int):haxe.Int64 {
		return haxe.Int64.make(getInt32(pos + 4), getInt32(pos));
	}

	public function getFloat(pos:Int):Float {
		return untyped __ruby__("{0}.slice({1}, 4).pack('C*').unpack1('e')", data, pos);
	}

	public function getDouble(pos:Int):Float {
		return untyped __ruby__("{0}.slice({1}, 8).pack('C*').unpack1('E')", data, pos);
	}

	public function toHex():String {
		var out = new StringBuf();
		var chars = "0123456789abcdef";
		for (i in 0...length) {
			var byte = get(i);
			out.addChar(chars.charCodeAt(byte >> 4));
			out.addChar(chars.charCodeAt(byte & 15));
		}
		return out.toString();
	}

	public function toString():String {
		return decode(data);
	}

	/**
		Decodes UTF-8 bytes to a string. A byte sequence that is not valid UTF-8
		becomes U+FFFD, as on the JavaScript target; an invalid Ruby string would
		raise later in an unrelated String operation.
	**/
	static function decode(bytes:Array<Int>):String {
		return untyped __ruby__("{0}.pack('C*').force_encoding(Encoding::UTF_8).scrub", bytes);
	}
}
