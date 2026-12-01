// Checks haxe.Exception.previous. From the 2026-11-29 runtime review.
class Main {
	static function main() {
		try {
			throw new haxe.Exception("outer", new haxe.Exception("inner"));
		} catch (e:haxe.Exception) {
			Sys.println("3:" + e.previous.message);
		}
	}
}
