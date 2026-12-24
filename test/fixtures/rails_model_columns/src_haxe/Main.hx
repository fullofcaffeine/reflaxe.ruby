import controllers.BoardsController;
import models.Board;
import models.Card;
import rails.migration.Migration;

@:railsMigration({timestamp: "20260907000001", className: "CreateBoards", models: ["models.Board", "models.Card"]})
class CreateBoards extends Migration {}

class Main {
	static function main() {
		var controller:Class<BoardsController> = BoardsController;
		trace(controller != null);
	}
}
