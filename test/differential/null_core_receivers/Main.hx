// A null String or Array receiver of a core member fails, as on the interpreter (bead
// haxe_ruby-jlqg.92). The text helpers behind charAt, charCodeAt, indexOf, lastIndexOf, split,
// substr, and substring read their receiver with Ruby `to_s`, so a null String read as empty text,
// also for a negative position, which a helper answers before it reads the text. `copy()` and
// `toString()` of a null Array gave null and the text "null" (bead haxe_ruby-jlqg.91). Each call,
// and each method value when it is called, now fails, in both profiles. A value of another type
// behind Dynamic fails the same way (the helpers read an Int as its digits before). `Std.string`
// and `+` of a null Array still give "null". A receiver that holds a value keeps its result. The
// fixture prints only that a case failed, because the message text belongs to each target.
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
		strings();
		stringValues();
		arrays();
		arrayValues();
		otherTypes();
		present();
	}

	static function strings() {
		var s:String = make(null);
		check("charAt", () -> s.charAt(0));
		check("charAt negative", () -> s.charAt(-1));
		check("charCodeAt", () -> s.charCodeAt(0));
		check("charCodeAt negative", () -> s.charCodeAt(-1));
		check("indexOf", () -> s.indexOf("a"));
		check("indexOf empty negative", () -> s.indexOf("", -1));
		check("lastIndexOf", () -> s.lastIndexOf("a"));
		check("lastIndexOf empty", () -> s.lastIndexOf("", 0));
		check("split", () -> s.split(","));
		check("split empty", () -> s.split(""));
		check("substr", () -> s.substr(0));
		check("substr count", () -> s.substr(1, 2));
		check("substring", () -> s.substring(0));
		check("substring end", () -> s.substring(0, 2));
		check("isSpace", () -> StringTools.isSpace(s, 0));
		check("fastCodeAt", () -> StringTools.fastCodeAt(s, 0));
		check("null result", () -> make((null : String)).charAt(0));
	}

	static function stringValues() {
		var s:String = make(null);
		var charAt = s.charAt;
		var charCodeAt = s.charCodeAt;
		var indexOf = s.indexOf;
		var lastIndexOf = s.lastIndexOf;
		var split = s.split;
		var substr = s.substr;
		var substring = s.substring;
		check("charAt value", () -> charAt(0));
		check("charCodeAt value", () -> charCodeAt(0));
		check("indexOf value", () -> indexOf("a"));
		check("lastIndexOf value", () -> lastIndexOf("a"));
		check("split value", () -> split(","));
		check("substr value", () -> substr(0, 1));
		check("substring value", () -> substring(0, 1));
		check("callback", () -> [0, 1].map(s.charAt));
	}

	static function arrays() {
		var a:Array<Int> = make(null);
		check("copy", () -> a.copy());
		check("copy length", () -> a.copy().length);
		check("toString", () -> a.toString());
		check("toString in text", () -> "items " + a.toString());
		check("Std.string", () -> Std.string(a));
		check("concatenation", () -> "items " + a);
		var words:Array<String> = make(null);
		check("copy of words", () -> words.copy());
		check("toString of words", () -> words.toString());
	}

	static function arrayValues() {
		var a:Array<Int> = make(null);
		var copy = a.copy;
		var text = a.toString;
		check("copy value", () -> copy());
		check("toString value", () -> text());
	}

	static function otherTypes() {
		var number:Dynamic = 123;
		var s:String = number;
		check("Int charAt", () -> s.charAt(1));
		check("Int charCodeAt", () -> s.charCodeAt(1));
		check("Int indexOf", () -> s.indexOf("2"));
		check("Int substr", () -> s.substr(1));
		var text:Dynamic = "text";
		var a:Array<Int> = text;
		check("String copy", () -> a.copy());
		check("String toString", () -> a.toString());
	}

	static function present() {
		var s:String = make("héllo");
		check("present charAt", () -> s.charAt(1) + s.charAt(-1) + "|");
		check("present charCodeAt", () -> s.charCodeAt(1) + " " + s.charCodeAt(-1));
		check("present indexOf", () -> s.indexOf("l") + " " + s.indexOf("", -1) + " " + s.lastIndexOf("l"));
		check("present split", () -> s.split("l"));
		check("present substr", () -> s.substr(1, 2) + " " + s.substring(3, 1));
		var charAt = s.charAt;
		check("present charAt value", () -> charAt(4));
		var a:Array<Int> = make([3, 1, 2]);
		var copied = a.copy();
		copied.push(4);
		check("present copy", () -> copied + " " + a + " " + (copied != a));
		check("present toString", () -> a.toString());
		var copy = a.copy;
		var text = a.toString;
		check("present values", () -> copy().length + " " + text());
		check("empty", () -> [].copy().length + " " + [].toString());
	}
}
