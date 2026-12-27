import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;
import shared.BoardKeys;

@:railsTest("wrong_haxe_test")
class WrongTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("the values of the session", () -> {
			equal("1", session().get(BoardKeys.lastBoardId));
			includes(session().get(BoardKeys.recentTitles), 1);
			nilValue(session().get("last_board_id"));
		});
	}
}

class Main {
	static function main() {
		var kept:Null<Class<WrongTest>> = null;
		trace(kept == null);
	}
}
