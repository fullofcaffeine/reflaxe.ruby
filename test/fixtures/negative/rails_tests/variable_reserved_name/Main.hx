import models.Todo;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;

@:railsTest("controllers/todos_note_haxe_test")
class TodosNoteTest extends RequestTestCase {
	static var response:String;

	@:railsTests
	static function define():Void {
		test("stores", () -> response = "x");
	}
}

class Main {
	static function main() {
		var kept:Null<Class<TodosNoteTest>> = null;
		trace(kept == null);
	}
}
