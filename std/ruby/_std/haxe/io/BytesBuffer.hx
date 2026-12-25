package haxe.io;

/**
	Ruby-backed `haxe.io.BytesBuffer` over the `Array<Int>` store of `Bytes`.

	The upstream class stores a byte as it comes, and `BytesInput` reads the store
	directly, so `addByte(300)` came back as 300. Here the low eight bits go in, as
	on the other Haxe targets. Whole blocks go through `Array#concat` instead of
	one push for each byte.
**/
class BytesBuffer {
	/** The number of bytes added so far. **/
	public var length(get, never):Int;

	var b:BytesData;

	public function new() {
		b = [];
	}

	inline function get_length():Int {
		return b.length;
	}

	public inline function addByte(byte:Int):Void {
		b.push(byte & 0xff);
	}

	public inline function add(src:Bytes):Void {
		addBytes(src, 0, src.length);
	}

	public inline function addString(v:String, ?encoding:Encoding):Void {
		add(Bytes.ofString(v, encoding));
	}

	public function addInt32(v:Int):Void {
		addByte(v);
		addByte(v >> 8);
		addByte(v >> 16);
		addByte(v >>> 24);
	}

	public function addInt64(v:haxe.Int64):Void {
		addInt32(v.low);
		addInt32(v.high);
	}

	public inline function addFloat(v:Float):Void {
		addInt32(FPHelper.floatToI32(v));
	}

	public inline function addDouble(v:Float):Void {
		addInt64(FPHelper.doubleToI64(v));
	}

	public function addBytes(src:Bytes, pos:Int, len:Int):Void {
		if (pos < 0 || len < 0 || pos + len > src.length) {
			throw Error.OutsideBounds;
		}
		untyped __ruby__("{0}.concat({1}[{2}, {3}])", b, src.getData(), pos, len);
	}

	/** The bytes, without a copy. The buffer gives its store away and must not be used again, as in the Haxe std. **/
	public function getBytes():Bytes {
		var bytes = new Bytes(b.length, b);
		b = null;
		return bytes;
	}
}
