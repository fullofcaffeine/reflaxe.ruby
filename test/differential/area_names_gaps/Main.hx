// The case from the names area that does not match the interpreter today: a structure field
// named `length` that is read through Dynamic. The compiler takes `.length` on a Dynamic value
// as the Array or String length, so Ruby gives the number of fields. The cases that match are in
// area_names_members. From the 2026-11-29 compiler review.
class Main {
	static function main() {
		var o = {
			length: 6,
			size: 7,
			keys: 8
		};
		Sys.println(o.length + o.size + o.keys);
		var d:Dynamic = o;
		Sys.println(d.size + d.keys);
		Sys.println(d.length);
	}
}
