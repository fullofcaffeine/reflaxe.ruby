// Area fixture: std runtime behavior that once differed from the interpreter (bead haxe_ruby-d4ue.5): Sys.println of text that ends in a newline, StringTools.urlDecode of a malformed
// escape, StringTools.trim next to NUL, haxe.io.Bytes as UTF-8 bytes (Base64, Md5, Sha1, BytesBuffer, BytesInput, BytesOutput), haxe.Serializer and haxe.Unserializer, and haxe.Utf8.
import haxe.io.Bytes;

enum Shape {
	Dot;
	Circle(r:Int);
	Rect(w:Int, h:Int, label:String);
}

class Point {
	public var x:Int;
	public var y:Int;
	public var tag:String;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
		tag = "p";
	}
}

class Custom {
	public var n:Int;

	public function new(n:Int) {
		this.n = n;
	}

	@:keep function hxSerialize(s:haxe.Serializer) {
		s.serialize(n * 2);
	}

	@:keep function hxUnserialize(u:haxe.Unserializer) {
		n = u.unserialize();
	}
}

class Main {
	static function t(name:String, f:Void->Void) {
		try {
			f();
		} catch (e:Dynamic) {
			Sys.println(name + " EXC");
		}
	}

	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function s(x:String):String
		return x;

	static function codes(x:String):String
		return [for (i in 0...x.length) x.charCodeAt(i)].join(",");

	static function bytes(b:Bytes):String
		return [for (i in 0...b.length) b.get(i)].join(",");

	static function round(v:Dynamic):String {
		var text = haxe.Serializer.run(v);
		return text + " -> " + haxe.Serializer.run(haxe.Unserializer.run(text));
	}

	static function main() {
		t("println", () -> {
			Sys.println("nl\n");
			Sys.println(s("dyn\n"));
			Sys.println("");
			Sys.println(s("\n"));
			Sys.println("a\n\n");
			var f:Dynamic->Void = Sys.println;
			f("value\n");
			var d:Dynamic = "any\n";
			Sys.println(d);
			Sys.println([1, 2]);
			Sys.println(null);
			Sys.print("no newline");
			Sys.print("\n");
		});
		t("urlDecode", () -> {
			p(StringTools.urlDecode("%zz"));
			p(StringTools.urlDecode("a%2"));
			p(StringTools.urlDecode("a%"));
			p(StringTools.urlDecode("%4"));
			p(StringTools.urlDecode("%41%zq%42"));
			p(StringTools.urlDecode("a+b%20c"));
			p(StringTools.urlDecode("%C3%A9t%c3%a9"));
			p(StringTools.urlDecode("100%25"));
			p(StringTools.urlDecode("%%41"));
			p(StringTools.urlDecode("%4g1"));
			p(StringTools.urlDecode(""));
			var f = StringTools.urlDecode;
			p(f("%zz%41"));
		});
		t("trim", () -> {
			p(codes(StringTools.trim(s("x\x00"))));
			p(codes(StringTools.trim(s("\x00x\x00"))));
			p(codes(StringTools.trim(s(" \t\r\n\x0B\x0Cx \t\r\n\x0B\x0C"))));
			p(codes(StringTools.ltrim(s("\x00 x"))));
			p(codes(StringTools.rtrim(s("x \x00"))));
			p(codes(StringTools.rtrim(s("x\x00 "))));
			p(codes(StringTools.trim(s("  "))));
			p(StringTools.isSpace(s("\x00"), 0));
			var f = StringTools.trim;
			p(codes(f(s(" y\x00 "))));
		});
		t("bytes", () -> {
			var b = Bytes.ofString(s("héllo"));
			p(b.length);
			p(bytes(b));
			p(b.toString());
			p(b.toHex());
			p(b.getString(0, 3));
			p(b.getString(1, 2));
			p(b.sub(1, 2).toString());
			p(haxe.crypto.Base64.encode(b));
			p(haxe.crypto.Base64.decode("aMOpbGxv").toString());
			p(haxe.crypto.Base64.decode("aMOpbGxv").length);
			p(haxe.crypto.Md5.encode(s("héllo")));
			p(haxe.crypto.Md5.make(b).toHex());
			p(haxe.crypto.Sha1.encode(s("héllo")));
			p(haxe.crypto.Sha1.make(b).toHex());
			p(haxe.crypto.Sha256.encode(s("héllo")));
			p(haxe.crypto.Crc32.make(b));
			p(haxe.crypto.Adler32.make(b));
			var wide = Bytes.ofString(s("€ ž"));
			p(wide.length);
			p(bytes(wide));
			p(wide.toString());
			p(wide.toString().length);
			p(haxe.crypto.Base64.encode(wide));
			var ascii = Bytes.ofString("plain");
			p(ascii.length);
			p(ascii.toString());
			p(Bytes.ofString("").length);
			var raw = Bytes.alloc(3);
			raw.set(0, 0x41);
			raw.set(1, 0x7A);
			raw.set(2, 0x30);
			p(raw.toString());
		});
		t("bytes io", () -> {
			var buffer = new haxe.io.BytesBuffer();
			buffer.addString(s("é€"));
			buffer.addByte(33);
			buffer.add(Bytes.ofString(s("ü")));
			var built = buffer.getBytes();
			p(built.length);
			p(bytes(built));
			p(built.toString());
			var out = new haxe.io.BytesOutput();
			out.writeString(s("naïve"));
			out.writeByte(10);
			var written = out.getBytes();
			p(written.length);
			p(bytes(written));
			var input = new haxe.io.BytesInput(Bytes.ofString(s("één\ntwee")));
			p(input.readLine());
			p(input.readString(4));
			var all = new haxe.io.BytesInput(Bytes.ofString(s("añb")));
			p(all.readAll().toString());
			var ucs = new haxe.io.BytesInput(Bytes.ofString(s("äb")));
			p(ucs.readByte());
			p(ucs.readByte());
			p(ucs.readByte());
		});
		t("serializer", () -> {
			p(round([s("a"), s("b")]));
			p(round(s("héllo-wörld_1.2")));
			p(round([s("x"), s("x"), s("y")]));
			p(round(12));
			p(round(0));
			p(round(-7));
			p(round(1.5));
			p(round(-0.25));
			p(round(true));
			p(round(false));
			p(round(null));
			p(round([1, 2, 3]));
			p(round([null, null, 1, null]));
			p(round([]));
			p(round([[1], [2, 3]]));
			// One field for each structure: the field order of a structure is not specified.
			p(round({name: s("n")}));
			p(round({nested: {list: [1, 2]}}));
			p(round({}));
			p(round(Dot));
			p(round(Circle(3)));
			p(round(Rect(1, 2, s("r"))));
			p(round([Dot, Circle(1)]));
			p(round(Math.NaN));
			p(round(Math.POSITIVE_INFINITY));
			p(round(Math.NEGATIVE_INFINITY));
		});
		t("unserializer", () -> {
			var strings:Array<String> = haxe.Unserializer.run(haxe.Serializer.run([s("a"), s("bé")]));
			p(strings.length);
			p(strings[1]);
			var obj:{
				name:String,
				count:Int,
				ok:Bool,
				ratio:Float,
				list:Array<Int>,
				nested:{v:String}
			} = haxe.Unserializer.run(haxe.Serializer.run({
				name: s("n"),
				count: 2,
				ok: true,
				ratio: 0.5,
				list: [4, 5],
				nested: {v: s("deep")}
			}));
			p(obj.name);
			p(obj.count + 1);
			p(obj.ok);
			p(obj.ratio);
			p(obj.list[1]);
			p(obj.nested.v);
			var shape:Shape = haxe.Unserializer.run(haxe.Serializer.run(Rect(4, 5, s("box"))));
			p(switch shape {
				case Rect(w, h, label): label + ":" + (w * h);
				case _: "other";
			});
			p((haxe.Unserializer.run("i42") : Int) + 1);
			p((haxe.Unserializer.run("d1.5") : Float) * 1.5);
			p((haxe.Unserializer.run("t") : Bool));
			p(haxe.Unserializer.run("n") == null);
			p((haxe.Unserializer.run("y7:h%C3%A9") : String));
			var serializer = new haxe.Serializer();
			serializer.useEnumIndex = true;
			serializer.serialize(Circle(9));
			p(serializer.toString());
			var back:Shape = haxe.Unserializer.run(serializer.toString());
			p(Type.enumIndex(back));
		});
		t("serializer objects", () -> {
			p(round(new Point(1, 2)));
			var point:Point = haxe.Unserializer.run(haxe.Serializer.run(new Point(8, 9)));
			p(point.x + point.y);
			p(point.tag);
			p(Std.isOfType(point, Point));
			p(round(new Custom(4)));
			var strings = new Map<String, Int>();
			strings.set("k", 1);
			p(round(strings));
			var ints = new Map<Int, String>();
			ints.set(3, "v");
			p(round(ints));
			var objects = new haxe.ds.ObjectMap<Point, Int>();
			objects.set(new Point(5, 6), 7);
			p(round(objects));
			var list = new List<Int>();
			list.add(1);
			list.add(2);
			p(round(list));
			p(round(Bytes.ofString(s("héllo"))));
			p(round(Point));
			p(round(Shape));
			var cached = new haxe.Serializer();
			cached.useCache = true;
			var shared = [1, 2];
			var equal = [1, 2];
			cached.serialize([shared, shared, equal]);
			p(cached.toString());
			var back:Array<Array<Int>> = haxe.Unserializer.run(cached.toString());
			back[0].push(3);
			p(back[1].length + " " + back[2].length);
			var failure = new haxe.Serializer();
			failure.serializeException(s("boom"));
			p(failure.toString());
			try {
				haxe.Unserializer.run(failure.toString());
			} catch (e:Dynamic) {
				p("thrown " + Std.string(e));
			}
		});
		t("serializer errors", () -> {
			try {
				haxe.Serializer.run(() -> 1);
			} catch (e:Dynamic) {
				p(Std.string(e));
			}
			try {
				haxe.Unserializer.run("Q");
			} catch (e:Dynamic) {
				p(Std.string(e));
			}
		});
		t("utf8", () -> {
			p(codes(haxe.Utf8.encode(s("abc"))));
			p(codes(haxe.Utf8.decode(s("abc"))));
			p(haxe.Utf8.length(s("héllo")));
			p(haxe.Utf8.charCodeAt(s("héllo"), 1));
			p(haxe.Utf8.sub(s("héllo"), 1, 3));
			p(haxe.Utf8.validate(s("héllo")));
			p(haxe.Utf8.compare(s("a"), s("b")));
			var u = new haxe.Utf8();
			u.addChar(104);
			u.addChar(233);
			p(u.toString());
			var seen = [];
			haxe.Utf8.iter(s("hé"), c -> seen.push(c));
			p(seen.join(","));
		});
	}
}
