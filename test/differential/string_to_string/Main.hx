// String.toString (bead haxe_ruby-jlqg.89). Haxe gives the String itself. The call used to lower
// to a Ruby method that String does not define, so it raised NoMethodError in both profiles. It
// is now Ruby `String#to_str`, which returns the receiver: a call on a literal, a local, a
// Null<String> that holds a value, a function result, a concatenation, a chain, and a method
// value. The receiver is evaluated once. A Dynamic value that holds a String keeps the Dynamic
// lowering. A null String fails, as every other String method does: the interpreter throws, and
// Ruby raises NoMethodError (a method value fails when it is taken, not when it is called). The
// fixture prints only that the call failed, because the message text belongs to each target.
class Main {
	static var calls = 0;

	static function make(text:Null<String>):Null<String>
		return text;

	static function counted(text:String):String {
		calls++;
		return text;
	}

	static function fails(label:String, run:Void->String):Void {
		try {
			Sys.println(label + " gave " + run());
		} catch (e:Dynamic) {
			Sys.println(label + " failed");
		}
	}

	static function main() {
		values();
		methodValues();
		chains();
		nulls();
	}

	static function values() {
		var s = "hello";
		Sys.println(s.toString());
		Sys.println("literal".toString());
		Sys.println("".toString() + "|");
		Sys.println("héllo wörld 😀".toString());
		Sys.println(s.toString() == s);
		Sys.println(s.toString().length);
		var maybe:Null<String> = make("maybe");
		Sys.println(maybe.toString());
		Sys.println(make("made").toString());
		var loose:Dynamic = "dynamic";
		Sys.println(loose.toString());
		Sys.println(Std.string(s.toString()));
		Sys.println("in " + s.toString() + " text");
		trace(s.toString());
		var items = ["first", "second"];
		Sys.println(items[1].toString());
		Sys.println(counted("once").toString() + " calls=" + calls);
	}

	static function methodValues() {
		var s = "bound";
		var f = s.toString;
		Sys.println(f());
		Sys.println(f() + f());
		calls = 0;
		var g = counted("captured").toString;
		Sys.println(g() + " " + g() + " calls=" + calls);
		var asFunction:Void->String = make("typed").toString;
		Sys.println(asFunction());
	}

	static function chains() {
		var s = "chain";
		Sys.println(s.toString().toUpperCase().toString());
		Sys.println(("a" + 1).toString() + "!");
		Sys.println(s.toString().substr(1).toString().charAt(0));
		Sys.println(s.toUpperCase().toString().toLowerCase());
	}

	static function nulls() {
		var missing = make(null);
		fails("null String", () -> missing.toString());
		fails("null result", () -> make(null).toString());
		fails("null in a chain", () -> missing.toString().toUpperCase());
		fails("null method value", () -> {
			var f = missing.toString;
			return f();
		});
		fails("present String", () -> make("present").toString());
	}
}
