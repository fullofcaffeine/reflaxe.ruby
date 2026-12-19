package test_haxe.models;

import rails.test.Assert.*;
import rails.test.Dsl.*;

// Demonstrates the optional RSpec adapter. The Haxe assertion DSL stays typed
// and compiler-erased, while Ruby output becomes an RSpec model spec. With the
// request spec, it contains every RSpec expectation that the adapter emits, so
// the RSpec run of `npm run test:scaffold-cli` checks each one in Rails. It
// also uses the helpers of its Haxe base class `AdapterModelTestBase`.
@:railsTestAdapter("rails.rspec")
@:railsTest("models/adapter_model_haxe_spec")
class AdapterModelHaxeSpec extends AdapterModelTestBase {
	// A static helper that a test calls. RailsHx emits it as a private method
	// in the `describe` block, which RSpec examples call like any method of
	// their example group. Its assertion uses the adapter of the file, so it
	// emits `expect(...).to eq(...)`.
	static function expectSum(left:Int, right:Int, sum:Int):Void {
		equal(sum, left + right);
	}

	@:railsTests
	static function define():Void {
		setup(() -> {
			truthy(true);
		});

		test("rspec adapter emits model expectations", () -> {
			equal(3, 1 + 2);
			notEqual("typed", "dynamic");
			falsy(false);
			includes(["typed", "rails"], "rails");
			notIncludes(["typed", "rails"], "dynamic");
			nilValue((null : Null<String>));
			notNil("value");
			assertDifference(() -> 1, 0, () -> {
				truthy(true);
			});
			assertNoDifference(() -> 1, () -> {
				truthy(true);
			});
			expectSum(1, 2, 3);
		});

		// A static helper of the Haxe base class, called through that class.
		test("rspec examples call inherited static helpers", () -> {
			equal("RAILS", AdapterModelTestBase.adapterLabel("rails"));
		});
	}

	// An instance helper of the Haxe base class. A `@:railsTests` block is
	// static code, so an instance helper is called from a `@:test` method,
	// which RSpec runs as an `it` example. This class does not override
	// `adapterName`, so the base version runs.

	@:test("rspec examples call inherited instance helpers")
	public function callsInheritedInstanceHelper():Void {
		expectAdapter("RSPEC");
	}
}
