// Checks that compile-time-only types (`@:rubyNoEmit`) stay usable where the
// generated Ruby needs no constant for them (haxe_ruby-jlqg.70): type
// annotations, typed null class and enum references, unchecked casts, a
// checked cast that the static type already proves, inline functions and
// variables, and macros. The compiler emits no Ruby for these types. A runtime
// use of one (a class value, a static call, `new`, an enum constructor,
// `Std.isOfType`, a checked cast, a catch type) is a compile error, which
// test/fixtures/negative/erased_types checks. The snapshot
// case `compile_time_only_type_uses` pins the generated Ruby.

@:rubyNoEmit
class Units {
	public static inline final DOZEN = 12;

	public static inline function dozens(count:Int):Int {
		return count * DOZEN;
	}

	public static macro function answer() {
		return macro 42;
	}
}

@:rubyNoEmit
enum Shade {
	Light;
	Dark;
}

@:rubyNoEmit
interface Labelled {}

class Main {
	static function describe(shade:Null<Shade>):String {
		return shade == null ? "no shade" : "a shade";
	}

	static function main() {
		var unitsRef:Class<Units> = null;
		var shadeRef:Enum<Shade> = null;
		Sys.println(unitsRef == null && shadeRef == null);
		Sys.println(Units.dozens(3));
		Sys.println(Units.DOZEN);
		Sys.println(Units.answer());
		Sys.println(describe(null));
		var anything:Null<String> = null;
		var units:Units = cast anything;
		Sys.println(units == null);
		var same:Units = cast(units, Units);
		Sys.println(same == null);
		var labelled:Labelled = cast anything;
		Sys.println(labelled == null);
	}
}
