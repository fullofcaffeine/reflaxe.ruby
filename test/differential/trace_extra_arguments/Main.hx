// Checks trace with more than one argument. haxe.Log.formatOutput in the Haxe standard
// library joins the extra arguments with ", " (Main.hx:8: 1, 2, x), and this target uses
// it. The interpreter has its own trace and joins them with "," (Main.hx:8: 1,2,x), so
// known-differences.json lists this fixture as intentional; see the oracle caveats in
// test/differential/README.md. From the 2026-11-29 compiler review; separated on 2026-12-01.
class Main {
	static function main() {
		trace(1, 2, "x");
	}
}
