import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.RequestTestCase;
import rails.test.TimeTravel.*;

@:railsTest("wrong_haxe_test")
class WrongTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("the times of a test", () -> {
			travelTo(Date.now());
			travelTo("2026-01-01");
			travel(3600);
			freezeTime(5);
		});
	}
}

class Main {
	static function main() {
		var kept:Null<Class<WrongTest>> = null;
		trace(kept == null);
	}
}
