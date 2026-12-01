// Checks a string literal with a NUL, an escape character, a backslash, a quote, a Unicode
// escape, and the Ruby interpolation starts `#$` and `#@`: its length, and its URL-encoded
// length. From the 2026-11-29 architecture review.
class Main {
	static function f(x:Float):Float
		return x;

	static function main():Void {
		var s = "nul:\x00|esc:\x1b|bs:\\|q:\"|u:\u00e9|hash:#$0 #@a";
		trace(s.length);
		trace(StringTools.urlEncode(s).length);
	}
}
