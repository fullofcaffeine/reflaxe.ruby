import rails.action_controller.FlashKey;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;

@:railsTest("wrong_haxe_test")
class WrongTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("the names of the flash", () -> {
			equal("Saved", flash.get("warning"));
			equal("Saved", flash.get(FlashKey.of("not a name")));
			equal("Saved", flash.notce());
			equal(1, flash.notice());
		});
	}
}

class Main {
	static function main() {
		var kept:Null<Class<WrongTest>> = null;
		trace(kept == null);
	}
}
