import rails.test.Dsl.*;

@:railsTest("runtime_test")
class RuntimeTest extends rails.test.RequestTestCase {
	@:railsTests static function define() {
		test("cast", () -> {
			var x = cast("text", RuntimeTest);
			Sys.println(x != null);
		});
	}
}

class Main {
	static function main() {
		var ref:Class<RuntimeTest> = null;
	}
}
