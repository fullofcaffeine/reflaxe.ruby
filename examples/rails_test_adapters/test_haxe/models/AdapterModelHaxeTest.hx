package test_haxe.models;

import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.ModelTestCase;

// Demonstrates the default RailsHx test adapter: omitting @:railsTestAdapter
// keeps Rails/Minitest output under test/generated/**/*_test.rb.
// It also shows the compatibility form, one `@:test` method for each test,
// and an instance helper that such a method calls.
@:railsTest("models/adapter_model_haxe_test")
class AdapterModelHaxeTest extends ModelTestCase {
	@:railsTests
	static function define():Void {
		test("default adapter emits minitest", () -> {
			equal("typed", "typed");
			truthy(true);
		});
	}

	@:test("test methods call instance helpers")
	public function callsInstanceHelper():Void {
		equal(4, testTwice(2));
	}

	// A helper, not a test: only `@:test` methods and `test(...)` blocks are
	// tests. RailsHx emits it below a Ruby `private` line. Its Ruby name
	// `test_twice` looks like a Minitest test method, but Minitest runs only
	// public methods, so it does not run this one (which takes an argument
	// and would fail).
	function testTwice(value:Int):Int {
		return value * 2;
	}
}
