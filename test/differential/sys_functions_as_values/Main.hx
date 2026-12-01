// Checks Sys.time and Sys.getEnv used as function values, Sys.getCwd through Reflect, and
// Sys.cpuTime. Only comparisons are printed, so the output is the same on each computer. From the
// 2026-11-29 runtime review.
class Main {
	static function apply(f:Dynamic->Void, v:Dynamic)
		f(v);

	static function main() {
		var t = Sys.time;
		Sys.println(t() > 1000.0);
		var ge = Sys.getEnv;
		Sys.println(ge("HOME") != null);
		Sys.println(Reflect.callMethod(Sys, Reflect.field(Sys, "getCwd"), []) != "");
		Sys.println(Sys.cpuTime() < 100000.0);
	}
}
