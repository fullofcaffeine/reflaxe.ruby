import models.Todo;
import rails.test.Fixtures.*;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;

@:railsTest("controllers/todos_note_haxe_test")
class TodosNoteTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("reads", () -> equal("Ship", fixture(Todo, "shpi").title));
	}
}

class Main {
	static function main() {
		var kept:Null<Class<TodosNoteTest>> = null;
		trace(kept == null);
	}
}
