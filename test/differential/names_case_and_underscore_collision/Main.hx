// Checks names that differ only in case or underscore and that @:native separates: classes
// Foo_Bar and FooBar, fields userId and userID, methods fooBar and foo_bar. Without @:native each
// pair is a compile error (scripts/ci/ruby-name-collision-diagnostics.js). Also methods named
// send and hash, an object as a Map key, and `#{` in a string literal. From the 2026-11-29
// architecture review.

@:native("FooUnderscoreBar")
class Foo_Bar {
	public function new() {}

	public function who()
		return "Foo_Bar";
}

class FooBar {
	public function new() {}

	public function who()
		return "FooBar";
}

class Thing {
	public var userId:Int = 1;
	@:native("user_id_upper") public var userID:Int = 2;

	public function new() {}

	public function fooBar():String
		return "camel";

	@:native("foo_bar_snake") public function foo_bar():String
		return "snake";

	public function send(x:Int):Int
		return x + 1;

	public function hash():Int
		return 42;
}

class Main {
	static function main():Void {
		var t = new Thing();
		trace(t.fooBar() + "/" + t.foo_bar());
		trace(t.userId + "/" + t.userID);
		trace(new Foo_Bar().who() + "/" + new FooBar().who());
		trace(t.send(1));
		var m = new Map<Thing, Int>();
		m.set(t, 1);
		trace(m.get(t));
		var s = "a#{1+1}b" + '$' + "{x}";
		trace(s);
		var f = function(a:Int) return a * 2;
		trace(f(3) - -2);
	}
}
