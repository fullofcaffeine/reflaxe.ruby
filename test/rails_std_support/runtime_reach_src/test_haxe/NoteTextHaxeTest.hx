package test_haxe;

import rails.test.Assert.*;
import rails.test.Dsl.*;

@:railsTest("note_text_haxe_test")
class NoteTextHaxeTest extends rails.test.ModelTestCase {
	@:railsTests static function define():Void {
		test("text of null and floats", () -> {
			assertEqual("note null 1.5-2", label(null, [1.5, 2.0]));
		});
	}

	static function label(name:Null<String>, parts:Array<Float>):String {
		return "note " + name + " " + parts.join("-");
	}
}
