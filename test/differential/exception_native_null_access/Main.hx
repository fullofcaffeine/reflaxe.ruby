// Checks that a method call on null is caught as haxe.Exception. From the 2026-11-29 runtime
// review.
class Main {
	static function main() {
		try {
			var a:Array<Int> = null;
			a.push(1);
		} catch (e:haxe.Exception) {
			Sys.println("5:caught native");
		}
	}
}
