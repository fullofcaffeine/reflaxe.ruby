// A structure field named `length` that is read through Dynamic. The compiler once took
// `.length` on a Dynamic value as the Array or String length, so Ruby gave the number of
// fields (haxe_ruby-jlqg.37). The value now decides at run time; area_dynamic_dispatch has the
// other receivers and members. The other cases of the names area are in area_names_members.
// From the 2026-11-29 compiler review.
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
