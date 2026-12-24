import models.Todo;
import models.User;
import rails.test.Fixtures.*;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;

@:railsTest("controllers/todos_note_haxe_test")
class TodosNoteTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("reads", () -> equal("Ada", fixture(User, "ada").name));
	}
}

class Main {
	static function main() {
		var kept:Null<Class<TodosNoteTest>> = null;
		trace(kept == null);
	}
}
