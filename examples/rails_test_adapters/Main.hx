import test_haxe.controllers.AdapterRequestHaxeSpec;
import test_haxe.models.AdapterModelHaxeSpec;
import test_haxe.models.AdapterModelHaxeTest;

// Rails example: tests written in Haxe, emitted as Minitest and RSpec files.
//
// Demonstrates: a `@:railsTest` class emits `test/generated/**/*_test.rb` by
// default, and `spec/generated/**/*_spec.rb` with
// `@:railsTestAdapter("rails.rspec")`. A function of a test class that a test
// calls becomes a private method of the generated test class, in both
// adapters: `AdapterModelHaxeSpec.expectSum` and the instance helper
// `AdapterModelHaxeTest.testTwice`. So does a function that the test class
// inherits from a Haxe base class (`AdapterModelTestBase`), which has no Ruby
// class of its own; an override in the test class replaces it.
// Evidence: `npm run test:snapshots` compares the text with
// `test/snapshots/m1/rails_test_adapters`. With `REQUIRE_RAILS=1`,
// `npm run test:scaffold-cli` runs the files in small Rails apps: the
// Minitest file with `bin/rails test`, and the two specs with
// `bundle exec rspec` in an app with rspec-rails.
// Limit: the request spec calls `get("/")` and `get("/legacy")` with plain
// String paths, not route helpers. The example has no routes; the RSpec app
// of that lane owns them.
class Main {
	static function main():Void {
		// The imports compile the three test classes into Rails test files.
		// Only the test runner loads those files, so runtime code does not
		// name the classes.
		Sys.println("test adapters");
	}
}
