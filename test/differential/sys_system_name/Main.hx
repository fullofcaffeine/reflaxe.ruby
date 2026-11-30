// Checks Sys.systemName(). Haxe gives "Mac", "Linux", "Windows", or "BSD". From the
// 2026-11-29 runtime review.
class Main {
	static function apply(f:Dynamic->Void, v:Dynamic)
		f(v);

	static function main() {
		Sys.println(Sys.systemName());
	}
}
