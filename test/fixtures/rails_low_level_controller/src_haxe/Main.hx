import controllers.LowLevelController;

// Fixture entry point for the `rails_low_level_controller` snapshot case.
// Ruby output: `app/controllers/low_level_controller.rb`.
@:rubyNoEmit
class Main {
	static function main() {
		var controller:LowLevelController = null;
		Sys.println(controller == null);
	}
}
