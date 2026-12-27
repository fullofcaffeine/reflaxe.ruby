import controllers.BoardsController;
import models.Board;
import models.Card;
import models.Cover;
import models.Step;
import rails.migration.Migration;
import test_haxe.HelpersHaxeSpec;
import test_haxe.HelpersHaxeTest;

@:railsMigration({timestamp: "20261224000001", className: "CreateBoards", models: ["models.Board", "models.Card", "models.Cover", "models.Step"]})
class CreateBoards extends Migration {}

// The app of `npm run test:rails-test-helpers`: one controller, a job and a mail,
// and the same tests as a Minitest file and as an RSpec file. The snapshot
// `rails_test_helpers` has the text of both.

@:rubyNoEmit
class Main {
	static function main() {}
}
