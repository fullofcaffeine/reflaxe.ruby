package test_haxe;

import models.Note;
import rails.test.Assert.*;
import rails.test.Dsl.*;

// Both tests fail. The lane reads what `rails test` prints for them.
@:railsTest("note_haxe_test")
class NoteHaxeTest extends rails.test.ModelTestCase {
	@:railsTests
	static function define():Void {
		test("an assertion fails", () -> {
			var note = Note.build({title: "kite"});
			equal("boat", note.title); // fail:assertion
		});

		test("the application raises", () -> {
			Note.build({title: "kite"}).broken(); // at:test
		});
	}
}
