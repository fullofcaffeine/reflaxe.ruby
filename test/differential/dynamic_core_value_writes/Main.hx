// A field write on an Array or a String without a static type. Neither has the
// field: the write was lost, and a later read gave null. `length` of an Array is
// real, and a structure takes every field.
class Main {
	static function check(name:String, value:Void->Dynamic) {
		var text = try Std.string(value()) catch (e:Dynamic) "error";
		Sys.println(name + ": " + text);
	}

	static function main() {
		var list:Dynamic = [1, 2];
		check("array", () -> {
			list.foo = 1;
			list.foo;
		});
		check("array length", () -> {
			list.length = 1;
			list.length;
		});
		var text:Dynamic = "x";
		check("string", () -> {
			text.foo = 1;
			text.foo;
		});
		check("string length", () -> {
			text.length = 3;
			text.length;
		});
		var structure:Dynamic = {a: 1};
		check("structure", () -> {
			structure.foo = 2;
			structure.foo;
		});
	}
}
