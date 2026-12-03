// Small std and class cases that drifted from the interpreter (bead haxe_ruby-jlqg.20):
// - StringTools.urlEncode keeps only letters, digits, `-`, `_`, and `.`; a space is `%20`,
//   and `*`, `~`, `'`, `(`, `)`, `!`, and NUL are percent-encoded. Other text is the `%XX`
//   form of its UTF-8 bytes. A method value gives the same text as a direct call.
// - Std.parseInt of a `0x` prefix with no hexadecimal digit is null.
// - Lambda.flatten and Lambda.flatMap.
// - Reflect.fields of a class instance lists its variables by Haxe name, an unassigned
//   variable too, and no method.
// - super.other() calls the superclass version of a method other than the running one,
//   also when a subclass further down overrides it.
// Each case runs in a helper that catches an exception, so one failure does not hide the
// next case.
class Base {
	public var x:Int = 1;

	var hidden:String = "p";

	public function new() {}

	public function over():String
		return "base.over";

	public function other():String
		return "base.other";

	public function add(a:Int, b:Int):Int
		return a + b;

	function secret(tag:String):String
		return "base.secret:" + tag;
}

class Mid extends Base {
	public var camelCase:String = "c";
	public var unset:Null<Int>;
	public var callback:Int->Int;

	public function new() {
		super();
	}

	override public function over():String
		return "mid.over>" + super.other() + ">" + super.add(2, 3) + ">" + super.secret("m");

	override public function other():String
		return "mid.other";

	public function toString():String
		return "Mid!";
}

class Leaf extends Mid {
	public function new() {
		super();
	}

	override public function other():String
		return "leaf.other";

	// `add` is declared two classes up; `over` is the one in Mid.
	public function leafOnly():String
		return "leaf>" + super.add(10, 20) + ">" + super.other() + ">" + super.over();
}

class Main {
	static function t(name:String, f:Void->Void) {
		try {
			f();
		} catch (e:Dynamic) {
			Sys.println(name + " EXC " + Std.string(e));
		}
	}

	static function p(v:Dynamic)
		Sys.println(Std.string(v));

	static function sortedFields(o:Dynamic):Array<String> {
		var fields = Reflect.fields(o);
		fields.sort(Reflect.compare);
		return fields;
	}

	static function main() {
		t("urlEncode", () -> {
			var ascii = new StringBuf();
			for (code in 0...128) {
				ascii.addChar(code);
			}
			var encoded = StringTools.urlEncode(ascii.toString());
			p(encoded);
			p(encoded.length);
			p(StringTools.urlEncode("a b&c/d?é"));
			p(StringTools.urlEncode("*'()!~-_.+"));
			p(StringTools.urlEncode("€ 𝄞"));
			p(StringTools.urlEncode(""));
			var encode = StringTools.urlEncode;
			p(encode("a b*"));
			p(["x y", "*"].map(StringTools.urlEncode));
			p(StringTools.urlDecode(StringTools.urlEncode("a b*+~")));
		});
		t("parseInt", () -> {
			for (text in [
				"0x", "0X", "0xg", "-0x", "+0x", " 0x", "0x 1", "0x-1", "0x1F", "0Xff", "-0x10", "+0x10", " 0x10", "0x10z", "0", "00x1", "x", "12abc", "0b11"
			]) {
				p("[" + text + "] => " + Std.parseInt(text));
			}
			var parse = Std.parseInt;
			p(parse("0x"));
			p(parse("0x2A"));
		});
		t("lambda", () -> {
			p(Lambda.flatten([[1, 2], [], [3]]));
			p(Lambda.flatMap([1, 2, 3], n -> [n, n * 10]));
			p(Lambda.flatMap([1, 2], n -> []).length);
			var list = new List<Int>();
			list.add(1);
			list.add(2);
			p(Lambda.flatMap(list, n -> [for (i in 0...n) "s" + n]));
			var lists = [list, list];
			p(Lambda.flatten(lists));
			var empty:Array<Array<String>> = [];
			p(Lambda.flatten(empty));
		});
		t("fields", () -> {
			p(sortedFields(new Base()));
			var mid = new Mid();
			p(sortedFields(mid));
			mid.unset = 3;
			mid.callback = n -> n + 1;
			p(sortedFields(mid));
			p(sortedFields(new Leaf()));
			p(sortedFields({b: 1, a: 2}));
		});
		t("super", () -> {
			p(new Mid().over());
			var leaf = new Leaf();
			p(leaf.over());
			p(leaf.other());
			p(leaf.leafOnly());
			var asBase:Base = leaf;
			p(asBase.over());
		});
	}
}
