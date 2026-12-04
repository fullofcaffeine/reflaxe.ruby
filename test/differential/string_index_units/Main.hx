// Checks that every String position and length counts Unicode code points, the unit of
// the Haxe interpreter and of Ruby `String#length` (docs/string-index-units.md). The text
// holds a character outside the Basic Multilingual Plane, which is one code point and two
// UTF-16 code units. Each group runs in a helper that catches an exception, so one failure
// does not hide the next group.
class Main {
	static function t(name:String, f:Void->Void) {
		try {
			f();
		} catch (e:Dynamic) {
			Sys.println(name + " EXC " + Std.string(e));
		}
	}

	static function p(name:String, v:Dynamic)
		Sys.println(name + " = " + Std.string(v));

	static function s(x:String):String
		return x;

	static function main() {
		var e = s("a😀b");
		t("length and characters", () -> {
			p("length", e.length);
			p("charAt", [
				e.charAt(0),
				e.charAt(1),
				e.charAt(2),
				"[" + e.charAt(3) + "]",
				"[" + e.charAt(-1) + "]"
			]);
			p("charCodeAt", [
				e.charCodeAt(0),
				e.charCodeAt(1),
				e.charCodeAt(2),
				e.charCodeAt(3),
				e.charCodeAt(-1)
			]);
			p("fromCharCode", String.fromCharCode(0x1F600) == "😀");
			p("fromCharCode length", String.fromCharCode(0x1F600).length);
			p("code", "😀".code);
		});
		t("substr", () -> {
			p("substr", [
				e.substr(1, 1),
				e.substr(2),
				e.substr(-1),
				e.substr(-2, 1),
				e.substr(0, -1),
				e.substr(1, -1),
				e.substr(-10),
				"[" + e.substr(5) + "]",
				e.substr(1, 100),
				"[" + e.substr(1, 0) + "]",
				"[" + e.substr(0, -5) + "]",
				e.substr(-10, 2)
			]);
			p("substring", [
				e.substring(1, 2),
				e.substring(2),
				e.substring(2, 1),
				e.substring(-1, 2),
				e.substring(1, 99)
			]);
			// The position that one operation returns is valid for the others.
			p("substr at indexOf", e.substr(e.indexOf("b"), 1));
			p("charAt at lastIndexOf", e.charAt(e.lastIndexOf("b")));
		});
		t("search", () -> {
			p("indexOf", [
				e.indexOf("b"),
				e.indexOf("b", 2),
				e.indexOf("b", 3),
				e.indexOf("😀"),
				e.indexOf("", 2),
				e.indexOf("", 9)
			]);
			p("lastIndexOf", [
				e.lastIndexOf("b"),
				e.lastIndexOf("a", 1),
				e.lastIndexOf("😀", 1),
				e.lastIndexOf("😀", 0),
				e.lastIndexOf(""),
				e.lastIndexOf("", 1)
			]);
			var a = s("abcabc");
			p("indexOf negative start", [
				a.indexOf("a", -1),
				a.indexOf("c", -1),
				a.indexOf("c", -2),
				a.indexOf("a", -100),
				a.indexOf("", -1),
				a.indexOf("ca", -4)
			]);
			p("lastIndexOf start", [
				a.lastIndexOf("a", -1),
				a.lastIndexOf("", -1),
				a.lastIndexOf("", 10),
				a.lastIndexOf("c", 100),
				a.lastIndexOf("bc", 1),
				a.lastIndexOf("bc", 0)
			]);
			p("split", [e.split(""), e.split("😀")]);
			p("split length", e.split("").length);
		});
		t("StringTools", () -> {
			p("fastCodeAt", [
				StringTools.fastCodeAt(e, 1),
				StringTools.fastCodeAt(e, 2),
				StringTools.unsafeCodeAt(e, 1)
			]);
			p("isEof", StringTools.isEof(StringTools.fastCodeAt(e, 3)));
			p("isSpace", [
				StringTools.isSpace(s("😀 "), 1),
				StringTools.isSpace(s("😀 "), 0),
				StringTools.isSpace(s("😀 "), 2)
			]);
			p("lpad", [
				StringTools.lpad(e, " ", 6),
				StringTools.lpad(e, "xy", 6),
				StringTools.lpad(e, "", 6)
			]);
			p("lpad length", StringTools.lpad(e, " ", 6).length);
			p("rpad", [StringTools.rpad(e, "😀", 6), StringTools.rpad(s("5"), "ab", 4)]);
			p("rpad length", StringTools.rpad(e, "😀", 6).length);
			p("replace", StringTools.replace(e, "", "-"));
			p("iterator", [for (c in StringTools.iterator(e)) c]);
			p("keyValueIterator", [for (k => c in StringTools.keyValueIterator(e)) k + ":" + c]);
			// A method value takes the same decision as a direct call.
			var codeAt = StringTools.fastCodeAt;
			var pad = StringTools.lpad;
			var space = StringTools.isSpace;
			p("method values", [Std.string(codeAt(e, 1)), pad(e, "-", 5), Std.string(space(s("😀 "), 1))]);
		});
		t("StringBuf", () -> {
			var sb = new StringBuf();
			sb.add(e);
			sb.addChar(0x1F600);
			sb.addSub(e, 1, 1);
			sb.addSub(e, 2);
			p("StringBuf", sb.toString());
			p("StringBuf length", sb.length);
		});
		t("iterators", () -> {
			p("StringIterator", [for (c in new haxe.iterators.StringIterator(e)) c]);
			p("StringKeyValueIterator", [for (k => c in new haxe.iterators.StringKeyValueIterator(e)) k + ":" + c]);
			p("StringIteratorUnicode", [for (c in new haxe.iterators.StringIteratorUnicode(e)) c]);
			p("StringKeyValueIteratorUnicode", [for (k => c in new haxe.iterators.StringKeyValueIteratorUnicode(e)) k + ":" + c]);
		});
		t("UnicodeString", () -> {
			var u:UnicodeString = e;
			p("UnicodeString length", u.length);
			p("UnicodeString charAt", [u.charAt(1), u.charAt(2)]);
			p("UnicodeString charCodeAt", [u.charCodeAt(1), u.charCodeAt(2), u.charCodeAt(3)]);
			p("UnicodeString search", [u.indexOf("b"), u.lastIndexOf("b"), u.indexOf("😀")]);
			p("UnicodeString substr", [u.substr(1, 1), u.substr(2), u.substring(1, 2)]);
			p("UnicodeString iterator", [for (c in u) c]);
			p("UnicodeString keyValueIterator", [for (k => c in u) k + ":" + c]);
		});
		t("order", () -> {
			// U+1F600 sorts after U+FFFF by code point, and before it by UTF-16 code unit.
			p("less than", [s("😀")<s("￿"), s("😀")>s("￿"), s("a") < s("b"), s("é") < s("z")]);
			p("Reflect.compare", Reflect.compare(s("😀"), s("￿")));
			var sorted = [s("😀"), s("￿"), s("a")];
			sorted.sort(Reflect.compare);
			p("sort", sorted[0] + "," + (sorted[1] == "￿") + "," + (sorted[2] == "😀"));
		});
		t("regular expression", () -> {
			var r = ~/b/;
			r.match(e);
			p("matchedPos", r.matchedPos());
			p("matchedLeft length", r.matchedLeft().length);
			p("substr at matchedPos", e.substr(r.matchedPos().pos));
			p("matchSub", r.matchSub(e, 2));
			var dot = ~/a(.)b/;
			p("dot", dot.match(e) && dot.matched(1) == "😀");
		});
		t("bytes and encodings", () -> {
			p("Bytes.ofString length", haxe.io.Bytes.ofString(e).length);
			p("Bytes.getString", haxe.io.Bytes.ofString(e).getString(1, 4));
			p("Json.stringify", haxe.Json.stringify(e));
			p("Json.parse length", (haxe.Json.parse('"\\ud83d\\ude00"') : String).length);
			p("Serializer", haxe.Serializer.run(e));
			p("Unserializer", haxe.Unserializer.run(haxe.Serializer.run(e)) == e);
			p("urlEncode", StringTools.urlEncode(e));
			p("htmlEscape", StringTools.htmlEscape(e));
			p("hex", StringTools.hex(0x1F600));
			p("toUpperCase length", e.toUpperCase().length);
		});
	}
}
