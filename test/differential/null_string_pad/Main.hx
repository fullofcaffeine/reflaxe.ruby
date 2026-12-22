// StringTools.lpad and rpad with a null String, as on the interpreter (bead haxe_ruby-jlqg.94).
// The runtime helpers read the text and the pad text with Ruby `to_s`, so a null String was empty
// text: `lpad(null, "*", 6)` gave "******" and a null pad text returned the text. The std shells
// behind a method value had a third result. Haxe reads the pad length first, so a null pad text
// fails; lpad then reads the length of the text, so a null text fails; rpad adds the text to a
// StringBuf, which gives "null". An empty pad text returns the text unchanged, also a null one.
// Each call and each method value now gives the result of the interpreter, in both profiles. A
// value of another type behind Dynamic follows the same reads: lpad and a pad text fail, and rpad
// adds the text of an Int. The fixture prints only that a case failed, because the message text
// belongs to each target.
class Main {
	static function make<T>(value:Null<T>):Null<T>
		return value;

	static function check(label:String, run:Void->Dynamic):Void {
		try {
			Sys.println(label + " gave " + Std.string(run()));
		} catch (e:Dynamic) {
			Sys.println(label + " failed");
		}
	}

	static function main() {
		calls();
		values();
		otherTypes();
		present();
	}

	static function otherTypes() {
		var number:Dynamic = 123;
		var s:String = number;
		check("Int lpad", () -> StringTools.lpad(s, "*", 6));
		check("Int rpad", () -> StringTools.rpad(s, "*", 6));
		check("Int lpad pad", () -> StringTools.lpad("ab", s, 6));
		check("Int rpad pad", () -> StringTools.rpad("ab", s, 6));
		check("Int empty pad", () -> StringTools.rpad(s, "", 6));
	}

	static function calls() {
		var s:String = make(null);
		var pad:String = make(null);
		var text:String = make("ab");
		check("lpad", () -> StringTools.lpad(s, "*", 6));
		check("lpad short", () -> StringTools.lpad(s, "*", 0));
		check("lpad negative", () -> StringTools.lpad(s, "*", -1));
		check("lpad empty pad", () -> StringTools.lpad(s, "", 6));
		check("lpad null pad", () -> StringTools.lpad(text, pad, 6));
		check("lpad null pad short", () -> StringTools.lpad(text, pad, 0));
		check("lpad both null", () -> StringTools.lpad(s, pad, 6));
		check("rpad", () -> StringTools.rpad(s, "*", 6));
		check("rpad length", () -> StringTools.rpad(s, "*", 6).length);
		check("rpad short", () -> StringTools.rpad(s, "*", 0));
		check("rpad exact", () -> StringTools.rpad(s, "*", 4));
		check("rpad long pad", () -> StringTools.rpad(s, "xy", 7));
		check("rpad empty pad", () -> StringTools.rpad(s, "", 6));
		check("rpad null pad", () -> StringTools.rpad(text, pad, 6));
		check("rpad null pad short", () -> StringTools.rpad(text, pad, 0));
		check("rpad both null", () -> StringTools.rpad(s, pad, 6));
		check("null result", () -> StringTools.rpad(make((null : String)), "-", 5));
	}

	static function values() {
		var s:String = make(null);
		var pad:String = make(null);
		var text:String = make("ab");
		var lpad = StringTools.lpad;
		var rpad = StringTools.rpad;
		check("lpad value", () -> lpad(s, "*", 6));
		check("lpad value empty pad", () -> lpad(s, "", 6));
		check("lpad value null pad", () -> lpad(text, pad, 6));
		check("rpad value", () -> rpad(s, "*", 6));
		check("rpad value empty pad", () -> rpad(s, "", 6));
		check("rpad value null pad", () -> rpad(text, pad, 6));
		check("callback", () -> [make("a"), s].map(value -> StringTools.rpad(value, ".", 5)));
	}

	static function present() {
		var text:String = make("ab");
		var lpad = StringTools.lpad;
		var rpad = StringTools.rpad;
		check("present lpad", () -> StringTools.lpad(text, "xy", 5)
			+ " "
			+ StringTools.lpad(text, "*", 1)
			+ " "
			+ StringTools.lpad(text, "", 5));
		check("present rpad", () -> StringTools.rpad(text, "xy", 5)
			+ " "
			+ StringTools.rpad(text, "*", 1)
			+ " "
			+ StringTools.rpad(text, "", 5));
		check("present values", () -> lpad(text, "0", 4) + " " + rpad(text, "0", 4) + " " + lpad(text, "", 4));
		check("present unicode", () -> StringTools.lpad("é😀", "-", 4) + " " + StringTools.rpad("é😀", "-", 4));
		check("present empty", () -> "[" + StringTools.lpad("", "-", 2) + StringTools.rpad("", "", 2) + "]");
	}
}
