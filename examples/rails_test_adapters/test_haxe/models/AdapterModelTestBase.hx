package test_haxe.models;

import rails.test.Assert.*;
import rails.test.ModelTestCase;

// A Haxe base class that two Rails tests share: `AdapterModelHaxeTest`
// (Minitest) and `AdapterModelHaxeSpec` (RSpec).
//
// It extends `ModelTestCase`, so only tests can use it, and RailsHx emits no
// Ruby class for it. Each generated test class extends Rails' own test case
// (`ActiveSupport::TestCase`, or an RSpec example group), not this class. So
// each function of this class that a test reaches becomes a private method of
// that test's Rails class, like a helper that the test declares itself, and an
// assertion in it uses the adapter of that file: `assert_equal` in the
// Minitest file, `expect(...).to eq(...)` in the spec. A function that no
// test reaches is not emitted (haxe_ruby-5ef1.47).
// Type safety: the helpers are ordinary typed Haxe functions, so a test that
// passes the wrong type, or calls a helper that the base does not declare,
// fails to compile; completion lists them on `this` and on the class.
class AdapterModelTestBase extends ModelTestCase {
	// A static helper: `AdapterModelTestBase.adapterLabel("rails")` in a test
	// emits `self.adapter_label("rails")`.
	static function adapterLabel(name:String):String {
		return name.toUpperCase();
	}

	// An instance helper that calls a function that a test class may
	// override. As in Haxe, the nearest definition wins: the Minitest class
	// overrides `adapterName`, so its file defines its own `adapter_name`,
	// and the spec, which does not, gets this one.
	function expectAdapter(expected:String):Void {
		equal(expected, adapterLabel(adapterName()));
	}

	function adapterName():String {
		return "rspec";
	}
}
