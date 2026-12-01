// Checks Sys.println used as a function value: from a local, as an argument, and with
// Lambda.iter. From the 2026-11-29 runtime review.
class Main {
	static function apply(f:Dynamic->Void, v:Dynamic)
		f(v);

	static function main() {
		var pr = Sys.println;
		pr("via-ref");
		apply(Sys.println, "via-arg");
		Lambda.iter(["a", "b"], Sys.println);
	}
}
