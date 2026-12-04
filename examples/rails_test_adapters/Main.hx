import test_haxe.controllers.AdapterRequestHaxeSpec;
import test_haxe.models.AdapterModelHaxeSpec;
import test_haxe.models.AdapterModelHaxeTest;

// Rails example: tests written in Haxe, emitted as Minitest and RSpec files.
//
// Demonstrates: a `@:railsTest` class emits `test/generated/**/*_test.rb` by
// default, and `spec/generated/**/*_spec.rb` with
// `@:railsTestAdapter("rails.rspec")`.
// Limit: the output is compile-only. No Rails or RSpec process runs these
// generated files. `npm run test:snapshots` compares their text with
// `test/snapshots/m1/rails_test_adapters`. For generated tests that Rails
// runs, see `examples/todoapp_rails`.
// Limit: the request spec calls `get("/")` with a plain String path, not a
// route helper.
class Main {
	static function main():Void {
		var minitest:Class<AdapterModelHaxeTest> = AdapterModelHaxeTest;
		var rspecModel:Class<AdapterModelHaxeSpec> = AdapterModelHaxeSpec;
		var rspecRequest:Class<AdapterRequestHaxeSpec> = AdapterRequestHaxeSpec;
		Sys.println(minitest != null && rspecModel != null && rspecRequest != null);
	}
}
