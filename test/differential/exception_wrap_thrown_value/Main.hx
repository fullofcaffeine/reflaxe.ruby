// Checks that a thrown String is caught as haxe.Exception, with its message, text, and stack.
// From the 2026-11-29 runtime review.
class Main {
	static function main() {
		try {
			throw "raw";
		} catch (e:haxe.Exception) {
			Sys.println("4:" + e.message + ":" + Std.string(e) + ":" + (e.stack != null));
		}
	}
}
