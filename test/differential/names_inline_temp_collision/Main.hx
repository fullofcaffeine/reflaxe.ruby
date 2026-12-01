// Checks that locals named out, string, needle, and value keep their values next to inlined
// standard-library calls (StringTools.htmlEscape, StringTools.hex), which use temporaries with
// the same names. From the 2026-11-29 architecture review.
class Main {
	static function main():Void {
		var out = "user-local";
		var string = "s";
		var needle = "n";
		var escaped = StringTools.htmlEscape("<b>", true);
		Sys.println('out=$out string=$string needle=$needle escaped=$escaped');
		var value = 7;
		var hex = StringTools.hex(255, 4);
		Sys.println('value=$value hex=$hex');
	}
}
