import haxe.CallStack;
import haxe.Exception;

// Each case raises an error, and `run` prints the Haxe places of its frames.
// `raise:NAME` marks the line of the throw, and `at:NAME` a line that must be
// in the stack too. scripts/ci/source-map.js compares the output with the marks.
class Main {
	static var limit = 2;

	static var started = run("static", () -> Cases.initialize()); // at:static

	static function run(name:String, body:Void->Void):String {
		try {
			body();
		} catch (error:Exception) {
			var places = [
				for (item in CallStack.exceptionStack())
					switch item {
						case FilePos(_, file, line):
							file + ":" + line;
						case _:
							"?";
					}
			];
			Sys.println(name + " " + places.join(" "));
		}
		return name;
	}

	static function main() {
		var cases = new Cases(limit);
		run("method", () -> cases.method());
		run("lambda", () -> cases.lambda([1, 2, 3]));
		run("multiline", () -> cases.multiline());
		run("argument", () -> cases.argument());
		run("inline", () -> {
			Cases.inlined(limit); // raise:inline
		});
		run("macro", () -> cases.macroBuilt());
		run("local", () -> cases.macroCallSite());
		run("library", () -> cases.library());
		run("for", () -> cases.forLoop());
		run("range", () -> cases.rangeLoop());
		run("while", () -> cases.whileLoop());
		run("switch", () -> cases.switchArm(Two(7)));
		run("value", () -> cases.switchValue(3));
		run("rethrow", () -> cases.rethrow());
		run("closure", cases.closure());
		run("property", () -> cases.name = "");
		run("default", () -> cases.manyDefaults());
		run("comprehension", () -> cases.comprehension());
		run("ternary", () -> cases.ternary(limit));
		// No case: nothing in the program catches the last error.
		if (Sys.args().contains("uncaught")) {
			cases.method(); // at:uncaught
		}
		if (Sys.args().contains("exit")) {
			Sys.exit(3);
		}
	}
}
