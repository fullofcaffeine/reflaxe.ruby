// Checks that an uncaught haxe.Exception stops the program with exit status 1. From the
// 2026-11-29 runtime review.
class Main {
	static function main() {
		throw new haxe.Exception("uncaught");
	}
}
