import models.Board;
import models.Card;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.RequestTestCase;

@:railsTest("wrong_haxe_test")
class WrongTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("a value that Haxe does not check", () -> {
			// The first one always passes, and Ruby stops at the second one. A Rails enum is a String in Ruby, so the last one can pass.
			notIncludes(["One"], 1);
			assertNotIncludes("One", ["One"]);
			includes(Card.all(), Board.first());
			includes(Card.order(Card.f.id.asc()).pluck(Card.f.state), "open");
		});
	}
}

class Main {
	static function main() {
		var kept:Null<Class<WrongTest>> = null;
		trace(kept == null);
	}
}
