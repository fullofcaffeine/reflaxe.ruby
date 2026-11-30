package test_haxe.models;

import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.ModelTestCase;

// Hostile literals in a generated Rails test.
//
// The test description is printed by the test-artifact emitter and the
// assertion arguments by the Ruby AST printer. Both must produce a Ruby string
// with the same characters as the Haxe literal. The smoke test evaluates the
// generated file against a recording stub and compares the recorded values.
@:railsTest("models/hostile_literal_haxe_test")
class HostileLiteralHaxeTest extends ModelTestCase {
	@:railsTests
	static function define():Void {
		test("describes #{6 * 7} and #{`echo PWNED`} #@secret #$0", () -> {
			equal("body #{6 * 7} #@secret #$0", "body #{`echo PWNED`}");
		});
	}
}
