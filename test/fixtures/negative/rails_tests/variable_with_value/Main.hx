import models.Todo;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;

@:railsTest("controllers/todos_note_haxe_test")
class TodosNoteTest extends RequestTestCase {
	static var expectedCount = 2;

	@:railsTests
	static function define():Void {
		test("counts", () -> equal(2, expectedCount));
	}
}

class Main {
	static function main() {
		var kept:Null<Class<TodosNoteTest>> = null;
		trace(kept == null);
	}
}
