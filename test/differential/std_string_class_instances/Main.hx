// The Haxe text of a class instance (bead haxe_ruby-jlqg.28). An instance without `toString`
// prints the Haxe name of its class, with its package, in place of Ruby's `#<Name:0x...>`
// text. The cases: a subclass, a class in a package, a private class, a `@:native` class, a
// generic class, an instance inside an array, a structure, a Map, and an enum value, null, and
// every conversion that Haxe owns (Std.string, `+`, interpolation, Sys.println, StringBuf,
// Array.join, trace, the message of a thrown instance). A `toString` method, also an
// inherited one, gives the text. A `toString` renamed with `@:native("to_s")` is hidden from
// Std.string, and a static `toString` does not count. Each structure and each Map has one
// field or entry: the order is not specified. See docs/profiles.md "Text Of Values".
import pack.Mod;

class Plain {
	public var n:Int;

	public function new(n:Int)
		this.n = n;
}

class Sub extends Plain {}

class Box<T> {
	public var value:T;

	public function new(value:T)
		this.value = value;
}

interface Shape {}

class Impl implements Shape {
	public function new() {}
}

abstract class Base {
	public function new() {}
}

class Concrete extends Base {}

@:native("RenamedNative")
class Renamed {
	public function new() {}
}

class StaticText {
	public function new() {}

	public static function toString():String
		return "static";
}

class NativeNamedText {
	public function new() {}

	@:native("to_s")
	public function toString():String
		return "renamed";
}

class Named {
	public function new() {}

	public function toString():String
		return "Named!";
}

class Derived extends Named {}

private class LocalHidden {
	public function new() {}
}

enum Holder {
	Hold(value:Plain);
}

class Main {
	static function show<T>(value:T)
		Sys.println(Std.string(value));

	static function main() {
		// Instances without toString.
		var plain = new Plain(5);
		show(plain);
		show(new Sub(1));
		show(new Mod());
		show(new SubType());
		show(MakeHidden.make());
		show(new LocalHidden());
		show(new Renamed());
		show(new Box(1));
		show(new Impl());
		show(new Concrete());
		show(new StaticText());
		show(new NativeNamedText());
		show(Type.createEmptyInstance(Plain));
		// Instances with a toString method.
		show(new Named());
		show(new Derived());
		// An instance inside another value.
		show([plain, new Sub(2)]);
		show({a: plain});
		show(["k" => plain]);
		show(Hold(plain));
		show(Wrap(new Mod()));
		show([new Named(), null]);
		// Null.
		var none:Plain = null;
		show(none);
		Sys.println("none=" + none);
		// Every conversion that Haxe owns.
		Sys.println("concat " + plain);
		Sys.println(plain + " concat");
		Sys.println('interpolated $plain ${new Derived()}');
		Sys.println(plain);
		var buffer = new StringBuf();
		buffer.add(plain);
		buffer.add(",");
		buffer.add(new Named());
		Sys.println(buffer.toString());
		Sys.println([plain, new Sub(3)].join("-"));
		trace(plain);
		try {
			throw plain;
		} catch (error:haxe.Exception) {
			Sys.println("message " + error.message);
		}
	}
}
