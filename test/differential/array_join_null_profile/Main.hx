// Array.join on a String, Int, or Bool array that holds a null element (bead haxe_ruby-jlqg.19).
// Haxe joins the null as the text "null", and the portable profile matches the interpreter.
// ruby_first keeps Ruby `Array#join` for these element types, and Ruby joins nil as empty
// text: an intentional difference, see docs/profiles.md "Text Of Values". Arrays of other
// element types use the Haxe text in both profiles; area_arr_gaps checks them.
class Main {
	static function main() {
		var strings:Array<String> = [null, "a"];
		Sys.println(strings.join("-"));
		var ints:Array<Null<Int>> = [1, null, 3];
		Sys.println(ints.join(","));
		var bools:Array<Null<Bool>> = [true, null];
		Sys.println(bools.join("|"));
		// Without a null element the two profiles print the same text.
		Sys.println(["a", "b"].join("-"));
		Sys.println([1, 2].join(","));
	}
}
