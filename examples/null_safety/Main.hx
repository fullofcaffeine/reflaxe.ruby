// Language tour: null safety.
//
// Demonstrates: `@:nullSafety(Strict)`, which makes the compiler track which
// values can be null.
// Mistake prevented: a method call on a value that can be null.
// In plain Ruby (general knowledge): `name.length` on nil raises
// `NoMethodError` when the line runs, and only on the path where the lookup
// found nothing.
// Type safety: `find` returns `Null<String>`, so `name` cannot be used as a
// `String` until the code checks it. After `name == null ? ... : ...` the
// compiler knows `name` is a `String` in the second branch. `??` gives a
// default and its result is a plain `String`.
// Try it: add `Sys.println(name.length);` after `var name = find(2);`
// -> Null safety: Cannot access "length" of a nullable value.
// IntelliSense: editors should show `name` as `Null<String>` and the result of
// `find(1) ?? "missing"` as `String`.
// Ruby output: ordinary Ruby nil checks. The check is done at compile time, so
// the output has no runtime null guard beyond the ones the source wrote.
@:nullSafety(Strict)
class Main {
	static function find(id:Int):Null<String> {
		return id == 1 ? "ruby" : null;
	}

	static function main():Void {
		var name = find(2);
		Sys.println(name == null ? "missing" : "len " + name.length);
		Sys.println(find(1) ?? "missing");
	}
}
