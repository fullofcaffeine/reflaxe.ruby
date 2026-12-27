// `__init__` in Rails output (scripts/ci/rails-autoload-smoke.js). `A` and `B` use each other in
// `__init__`: each loads the other from the end of its own body, so both orders work. The code of
// `Base` names its subclass, and Rails can load the subclass first: it is left out with a warning.
class Main {
	static function main() {
		var lines = Log.lines.copy();
		lines.sort(Reflect.compare);
		Sys.println(lines.join(","));
		Sys.println(A.v + " " + B.v + " " + new Kid().tag());
	}
}
