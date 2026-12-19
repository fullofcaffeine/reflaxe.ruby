// The text that Sys.println, Sys.print, trace, and Std.string give for a String (bead
// haxe_ruby-xq5l.25). A String that the compiler proves to hold a value is printed as it is,
// without HXRuby.stringify: a literal (also empty, multi-line, and Unicode text), a
// concatenation, a core String call, a ternary of proven values, a local whose every write is
// proven, an unchecked cast of such a value (an inlined Dynamic argument), and the text that
// trace builds. Every other String (Null<String>, a parameter, a field, a function result, an
// array or map read, a String that holds another value from Dynamic) and every Dynamic value
// keeps the helper, so null prints `null`. A `toString` that returns null gives `null` from
// Std.string, as on the interpreter. Sys.println of text that ends in a newline is a profile
// rule and is in std_println_trim_profile; Sys.print writes its text exactly in both
// profiles. See docs/profiles.md "Text Of Values".
class Named {
	public var name:String;

	public function new(name:String)
		this.name = name;
}

class NullText {
	public function new() {}

	public function toString():String
		return null;
}

class Main {
	static var unset:String;
	static var flag = true;

	static function show(text:String):Void
		Sys.println(text);

	static function make(text:Null<String>):Null<String>
		return text;

	static function optional(?text:String):Void
		Sys.println(text);

	// The shape of `ruby.Prelude.puts`: inlining wraps the argument in an unchecked TCast.
	static inline function say(value:Dynamic):Void
		Sys.println(value);

	static function main() {
		literals();
		proven();
		printed();
		traced();
		inlined();
		nullText();
		unproven();
	}

	static function literals() {
		Sys.println("plain");
		Sys.println("");
		Sys.println("first line\nsecond line");
		Sys.println("\ttab and  spaces ");
		Sys.println("héllo wörld ñ 日本語 😀");
		Sys.println(Std.string("std of a literal"));
		Sys.println(Std.string(""));
		Sys.println("a" + 1 + true + 2.5 + null);
	}

	static function proven() {
		var greeting = "hi";
		Sys.println(greeting);
		Sys.println(greeting + " there");
		Sys.println(Std.string(greeting));
		var built = "";
		for (i in 0...3) {
			built += "<" + i + ">";
		}
		Sys.println(built);
		var rewritten = "before";
		var rewrite = () -> rewritten = "after " + greeting;
		Sys.println(rewritten);
		rewrite();
		Sys.println(rewritten);
		Sys.println(flag ? "yes" : "no");
		Sys.println(!flag ? greeting : greeting + "!");
		Sys.println(greeting.toUpperCase() + " " + "MiXeD".toLowerCase());
		Sys.println("abc".substr(1) + "|" + "abc".charAt(9) + "|" + "abc".substring(5, 9) + "|");
		Sys.println("abc".charAt(9));
		Sys.println([1, 2, 3].join("-"));
		Sys.println(["x", "y"].join(""));
		Sys.println(StringTools.trim("  trimmed  "));
		Sys.println(StringTools.lpad("7", "0", 3));
		Sys.println(StringTools.replace("a.b.c", ".", "/"));
		Sys.println(String.fromCharCode(0x1F600) + String.fromCharCode(233));
		Sys.println(Std.string(42) + Std.string(1.5) + Std.string([1, null]));
		Sys.println(Std.string(Std.string(greeting)));
	}

	static function printed() {
		Sys.print("print ");
		Sys.print("");
		Sys.print("ends in a newline\n");
		Sys.print("two newlines\n\n");
		Sys.print("\n");
		var line = "local line\n";
		Sys.print(line);
		Sys.print("multi\nline\n");
		Sys.print("ünïcödé 😀\n");
		Sys.print(greetingFor("print") + "\n");
		var maybe:Null<String> = null;
		Sys.print(maybe);
		Sys.print("\n");
	}

	static function greetingFor(name:String):String
		return "hello " + name;

	static function traced() {
		var local = "traced local";
		trace("traced literal");
		trace(local);
		trace("");
		trace("multi\nline");
		trace(make(null));
		trace(1.5);
	}

	static function inlined() {
		var local = "said local";
		say("said literal");
		say(local + "!");
		say("");
		say(null);
		say(make(null));
		say(7);
		say(2.5);
		Sys.println((cast "cast text" : String));
		Sys.println((cast 5 : String));
		var loose:Dynamic = 1.0;
		Sys.println((cast loose : String));
	}

	static function nullText() {
		var empty = new NullText();
		var text = Std.string(empty);
		Sys.println(text == null ? "Std.string gave a null reference" : "Std.string gave the text " + text);
		Sys.println(Std.string(empty));
		Sys.println("in a concatenation: " + Std.string(empty));
		Sys.println(empty);
		Sys.print(Std.string(empty));
		Sys.print("\n");
	}

	static function unproven() {
		var maybe:Null<String> = null;
		Sys.println(maybe);
		maybe = "now set";
		Sys.println(maybe);
		var reassigned = "first";
		reassigned = make(null);
		Sys.println(reassigned);
		var viaClosure = "kept";
		var clear = () -> viaClosure = make(null);
		clear();
		Sys.println(viaClosure);
		show(null);
		show("shown");
		optional();
		optional("given");
		Sys.println(unset);
		Sys.println(new Named(null).name);
		Sys.println(new Named("named").name);
		Sys.println(make(null));
		Sys.println(make("made"));
		var items = ["only"];
		Sys.println(items[3]);
		Sys.println(items[0]);
		var map = ["key" => "value"];
		Sys.println(map.get("missing"));
		Sys.println(map.get("key"));
		var loose:Dynamic = "dynamic";
		Sys.println(loose);
		loose = null;
		Sys.println(loose);
		loose = 2.0;
		var notText:String = loose;
		Sys.println(notText);
		Sys.println(Std.string(notText));
		var picked = switch (items.length) {
			case 1: "one";
			default: null;
		}
		Sys.println(picked);
		Sys.print(null);
		Sys.print("\n");
	}
}
