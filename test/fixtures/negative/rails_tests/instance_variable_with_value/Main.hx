import models.Todo;
import rails.test.Assert.*;
import rails.test.RequestTestCase;

@:railsTest("controllers/todos_note_haxe_test")
class TodosNoteTest extends RequestTestCase {
	var title = "Ship";

	@:test("reads the title")
	public function readsTitle():Void {
		equal("Ship", title);
	}
}

class Main {
	static function main() {
		var kept:Null<Class<TodosNoteTest>> = null;
		trace(kept == null);
	}
}
