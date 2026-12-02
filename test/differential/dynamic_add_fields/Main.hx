// Checks `+` on two Dynamic fields when one of them is a String at run time. Haxe
// concatenates ("s" + 1.5 == "s1.5"). When the object's local has an inferred type, as in
// `var o = haxe.Json.parse(...)`, the compiler emits Ruby's `+` instead of the Dynamic
// addition helper, so Ruby raises a TypeError (haxe_ruby-jlqg.27). A local declared as
// Dynamic already uses the helper. Found on 2026-12-01 in the json case of area_misc_gaps.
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
	}
}
