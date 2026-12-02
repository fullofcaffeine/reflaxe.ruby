package haxe;

import haxe.ds.List;

/**
	Ruby implementation of `haxe.Serializer`.

	Why this override exists: the upstream class picks target-specific code with
	`#if`, and its fallback branch reads arrays and enum values as JavaScript-like
	objects (`v["length"]`, `v[0]`, `v[1]`). Ruby arrays and generated enum
	values do not answer those reads, so `Serializer.run(["a"])` failed. This
	copy keeps the upstream format and control flow and uses the typed `Type`
	and `Array` APIs in those two places.

	The output format is the Haxe serialization format
	(<https://haxe.org/manual/std-serialization-format.html>), so text written
	here is read by `haxe.Unserializer` on every Haxe target.

	`Dynamic` is kept where upstream has it: the serializer accepts any value and
	finds its shape with `Type.typeof`. Two formatting gaps come from other std
	functions and are tracked there, not here: `StringTools.urlEncode` writes a
	space as `+`, and a whole-number `Float` prints as `1.0`.
**/
class Serializer {
	/**
		Set to true when the values can hold circular references or repeated
		objects. An instance takes this value as its `useCache` default.
	**/
	public static var USE_CACHE = false;

	/**
		Write enum constructors by index and not by name. An instance takes this
		value as its `useEnumIndex` default.
	**/
	public static var USE_ENUM_INDEX = false;

	static var BASE64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789%:";

	var buf:StringBuf;
	var cache:Array<Dynamic>;
	var shash:haxe.ds.StringMap<Int>;
	var scount:Int;

	public var useCache:Bool;
	public var useEnumIndex:Bool;

	public function new() {
		buf = new StringBuf();
		cache = new Array();
		useCache = USE_CACHE;
		useEnumIndex = USE_ENUM_INDEX;
		shash = new haxe.ds.StringMap();
		scount = 0;
	}

	public function toString():String {
		return buf.toString();
	}

	function serializeString(s:String):Void {
		var x = shash.get(s);
		if (x != null) {
			buf.add("R");
			buf.add(x);
			return;
		}
		shash.set(s, scount++);
		buf.add("y");
		s = StringTools.urlEncode(s);
		buf.add(s.length);
		buf.add(":");
		buf.add(s);
	}

	function serializeRef(v:Dynamic):Bool {
		for (i in 0...cache.length) {
			if (sameReference(cache[i], v)) {
				buf.add("r");
				buf.add(i);
				return true;
			}
		}
		cache.push(v);
		return false;
	}

	/**
		The cache holds objects, and a reference means the same object. Ruby `==`
		compares arrays, hashes, and data values by content, so two equal but
		separate values would be written as one reference.
	**/
	static function sameReference(a:Dynamic, b:Dynamic):Bool {
		return untyped __ruby__("{0}.equal?({1})", a, b);
	}

	function serializeFields(v:{}):Void {
		for (f in Reflect.fields(v)) {
			serializeString(f);
			serialize(Reflect.field(v, f));
		}
		buf.add("g");
	}

	/** Writes the `n`/`u<count>` text for a run of nulls in an array. **/
	function serializeNulls(count:Int):Void {
		if (count == 1) {
			buf.add("n");
		} else if (count > 1) {
			buf.add("u");
			buf.add(count);
		}
	}

	function serializeBytes(v:haxe.io.Bytes):Void {
		buf.add("s");
		buf.add(Math.ceil((v.length * 8) / 6));
		buf.add(":");
		var i = 0;
		var max = v.length - 2;
		var b64 = BASE64;
		while (i < max) {
			var b1 = v.get(i++);
			var b2 = v.get(i++);
			var b3 = v.get(i++);
			buf.addChar(b64.charCodeAt(b1 >> 2));
			buf.addChar(b64.charCodeAt(((b1 << 4) | (b2 >> 4)) & 63));
			buf.addChar(b64.charCodeAt(((b2 << 2) | (b3 >> 6)) & 63));
			buf.addChar(b64.charCodeAt(b3 & 63));
		}
		if (i == max) {
			var b1 = v.get(i++);
			var b2 = v.get(i++);
			buf.addChar(b64.charCodeAt(b1 >> 2));
			buf.addChar(b64.charCodeAt(((b1 << 4) | (b2 >> 4)) & 63));
			buf.addChar(b64.charCodeAt((b2 << 2) & 63));
		} else if (i == max + 1) {
			var b1 = v.get(i++);
			buf.addChar(b64.charCodeAt(b1 >> 2));
			buf.addChar(b64.charCodeAt((b1 << 4) & 63));
		}
	}

	/**
		Serializes `v`. Every Haxe value can be serialized except a function.
		`useCache` and `useEnumIndex` change the output.
	**/
	public function serialize(v:Dynamic):Void {
		switch (Type.typeof(v)) {
			case TNull:
				buf.add("n");
			case TInt:
				var v:Int = v;
				if (v == 0) {
					buf.add("z");
					return;
				}
				buf.add("i");
				buf.add(v);
			case TFloat:
				var v:Float = v;
				if (Math.isNaN(v))
					buf.add("k");
				else if (!Math.isFinite(v))
					buf.add(if (v < 0) "m" else "p");
				else {
					buf.add("d");
					buf.add(v);
				}
			case TBool:
				buf.add(if (v) "t" else "f");
			case TClass(c):
				if (c == String) {
					serializeString(v);
					return;
				}
				if (useCache && serializeRef(v))
					return;
				// An `if` chain, not the upstream `switch`: a Ruby `case/when`
				// tests `Array === c`, which asks whether `c` is an array, not
				// whether `c` is the class `Array`.
				if (c == Array) {
					var items:Array<Dynamic> = v;
					var ucount = 0;
					buf.add("a");
					for (item in items) {
						if (item == null) {
							ucount++;
						} else {
							serializeNulls(ucount);
							ucount = 0;
							serialize(item);
						}
					}
					serializeNulls(ucount);
					buf.add("h");
				} else if (c == List) {
					buf.add("l");
					var v:List<Dynamic> = v;
					for (i in v)
						serialize(i);
					buf.add("h");
				} else if (c == Date) {
					var d:Date = v;
					buf.add("v");
					buf.add(d.getTime());
				} else if (c == haxe.ds.StringMap) {
					buf.add("b");
					var v:haxe.ds.StringMap<Dynamic> = v;
					for (k in v.keys()) {
						serializeString(k);
						serialize(v.get(k));
					}
					buf.add("h");
				} else if (c == haxe.ds.IntMap) {
					buf.add("q");
					var v:haxe.ds.IntMap<Dynamic> = v;
					for (k in v.keys()) {
						buf.add(":");
						buf.add(k);
						serialize(v.get(k));
					}
					buf.add("h");
				} else if (c == haxe.ds.ObjectMap) {
					buf.add("M");
					var v:haxe.ds.ObjectMap<Dynamic, Dynamic> = v;
					for (k in v.keys()) {
						serialize(k);
						serialize(v.get(k));
					}
					buf.add("h");
				} else if (c == haxe.io.Bytes) {
					serializeBytes(v);
				} else {
					if (useCache)
						cache.pop();
					if (Type.getInstanceFields(c).indexOf("hxSerialize") != -1) {
						buf.add("C");
						serializeString(Type.getClassName(c));
						if (useCache)
							cache.push(v);
						v.hxSerialize(this);
						buf.add("g");
					} else {
						buf.add("c");
						serializeString(Type.getClassName(c));
						if (useCache)
							cache.push(v);
						serializeFields(v);
					}
				}
			case TObject:
				// A class value is a Ruby `Class` and an enum type is a Ruby
				// `Module`; `Std.isOfType(v, Class)` does not answer that here.
				if (untyped __ruby__("{0}.is_a?(::Class)", v)) {
					buf.add("A");
					serializeString(Type.getClassName(v));
				} else if (untyped __ruby__("{0}.is_a?(::Module)", v)) {
					buf.add("B");
					serializeString(Type.getEnumName(v));
				} else {
					if (useCache && serializeRef(v))
						return;
					buf.add("o");
					serializeFields(v);
				}
			case TEnum(e):
				if (useCache) {
					if (serializeRef(v))
						return;
					cache.pop();
				}
				buf.add(useEnumIndex ? "j" : "w");
				serializeString(Type.getEnumName(e));
				if (useEnumIndex) {
					buf.add(":");
					buf.add(Type.enumIndex(v));
				} else
					serializeString(Type.enumConstructor(v));
				buf.add(":");
				var params:Array<Dynamic> = Type.enumParameters(v);
				buf.add(params.length);
				for (param in params)
					serialize(param);
				if (useCache)
					cache.push(v);
			case TFunction:
				throw "Cannot serialize function";
			default:
				throw "Cannot serialize " + Std.string(v);
		}
	}

	public function serializeException(e:Dynamic):Void {
		buf.add("x");
		serialize(e);
	}

	/** Serializes `v` with a new `Serializer` and returns the text. **/
	public static function run(v:Dynamic):String {
		var s = new Serializer();
		s.serialize(v);
		return s.toString();
	}
}
