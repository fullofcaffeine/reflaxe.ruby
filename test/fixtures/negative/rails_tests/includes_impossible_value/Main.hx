import models.Board;
import models.Card;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.RequestTestCase;

@:railsTest("wrong_haxe_test")
class WrongTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("a value that the collection cannot have", () -> {
			includes(["One"], 1);
			includes("One", true);
			includes([1, 2], "1");
			assertIncludes(["One"], ["One"]);
			includes(Card.order(Card.f.id.asc()).pluck(Card.f.state), Closed);
		});
	}
}

class Main {
	static function main() {
		var kept:Null<Class<WrongTest>> = null;
		trace(kept == null);
	}
}
