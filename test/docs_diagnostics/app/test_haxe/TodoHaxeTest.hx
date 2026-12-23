package test_haxe;

import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.ModelTestCase;

@:railsTest("models/todo_haxe_test")
class TodoHaxeTest extends ModelTestCase {
	static inline final EXPECTED = 2;

	static function double(value:Int):Int {
		return value * 2;
	}

	@:railsTests
	static function define():Void {
		test("doubles a value", () -> equal(EXPECTED, double(1)));
	}
}
