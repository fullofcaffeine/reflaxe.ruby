// Checks toUpperCase and toLowerCase on characters where Unicode full case mapping and the
// interpreter's one-character mapping give different text. Ruby `upcase` and `downcase` use
// the full mapping, as JavaScript does, and both profiles keep it on purpose
// (docs/string-index-units.md, "Case mapping").
class Main {
	static function s(x:String):String
		return x;

	static function main() {
		Sys.println(s("Hello é").toUpperCase());
		Sys.println(s("Hello É").toLowerCase());
		// One character becomes two: the length changes.
		Sys.println(s("ß").toUpperCase());
		Sys.println(s("ß").toUpperCase().length);
		Sys.println(s("ﬁ").toUpperCase());
	}
}
