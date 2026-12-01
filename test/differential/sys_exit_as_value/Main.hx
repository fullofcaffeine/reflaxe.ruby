// Checks Sys.exit used as a function value: the program must stop with that exit status.
// From the 2026-11-29 runtime review.
class Main {
	static function apply(f:Dynamic->Void, v:Dynamic)
		f(v);

	static function main() {
		var ex = Sys.exit;
		ex(3);
		Sys.println("after-exit");
	}
}
