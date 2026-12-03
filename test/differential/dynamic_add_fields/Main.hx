// Checks `+` on two Dynamic fields when one of them is a String at run time. Haxe
// concatenates ("s" + 1.5 == "s1.5"). A local with an inferred type, as in
// `var o = haxe.Json.parse(...)`, is not typed Dynamic: Haxe infers the structure
// `{d:Int, e:Int}` from the `+`. The compiler must still use the Dynamic addition helper for
// reads from such a local, and for a local declared as Dynamic or `Null<Dynamic>`
// (haxe_ruby-jlqg.27). Found on 2026-12-01 in the json case of area_misc_gaps.
class Main {
	static function main() {
		var inferred = haxe.Json.parse('{"d":"s","e":1.5}');
		try {
			Sys.println(inferred.d + inferred.e);
		} catch (e:Dynamic) {
			Sys.println("EXC");
		}
		var declared:Dynamic = haxe.Json.parse('{"d":"s","e":1.5}');
		Sys.println(declared.d + declared.e);
		// A nested read, a copy of a field, and `+=` keep the Dynamic value too.
		var nested = haxe.Json.parse('{"inner":{"a":"x","b":3},"n":2}');
		Sys.println(nested.inner.a + nested.inner.b);
		var copy = nested.inner.a;
		Sys.println(copy + nested.n);
		var total = nested.n;
		total += 3;
		Sys.println(total);
		var nullable:Null<Dynamic> = declared.d;
		Sys.println(nullable + declared.e);
	}
}
