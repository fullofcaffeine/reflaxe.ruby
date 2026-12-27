import rails.action_controller.CookieKey;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;
import shared.BoardKeys;

@:railsTest("wrong_haxe_test")
class WrongTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("the names of the cookies", () -> {
			equal("Plan", cookies().get("last_title"));
			equal("Plan", cookies().get(BoardKeys.warning));
			equal("Plan", cookies().get(CookieKey.of("Last-Title")));
			equal(1, cookies().get(BoardKeys.lastTitle));
			cookies().set(BoardKeys.lastTitle, "Plan");
		});
	}
}

class Main {
	static function main() {
		var kept:Null<Class<WrongTest>> = null;
		trace(kept == null);
	}
}
