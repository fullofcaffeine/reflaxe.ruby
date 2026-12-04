import test_haxe.controllers.AdapterRequestHaxeSpec;
import test_haxe.models.AdapterModelHaxeSpec;
import test_haxe.models.AdapterModelHaxeTest;

class Main {
	static function main():Void {
		// The imports compile the three test classes into Rails test files.
		// Only the test runner loads those files, so runtime code does not
		// name the classes.
		Sys.println("test adapters");
	}
}
