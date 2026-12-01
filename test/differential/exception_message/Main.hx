// Checks throw and catch of haxe.Exception, by its class and as Dynamic, and its message.
// From the 2026-11-29 runtime review.
class Main {
	static function main() {
		try {
			throw new haxe.Exception("boom");
		} catch (e:haxe.Exception) {
			Sys.println("1:" + e.message);
		}
		try {
			throw new haxe.Exception("d");
		} catch (e:Dynamic) {
			Sys.println("6:" + Std.string(e));
		}
	}
}
