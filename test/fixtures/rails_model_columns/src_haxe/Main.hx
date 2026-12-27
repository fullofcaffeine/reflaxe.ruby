import controllers.BoardsController;
import models.Board;
import models.Card;
import models.Ticket;
import rails.migration.Migration;

@:railsMigration({timestamp: "20260907000001", className: "CreateBoards", models: ["models.Board", "models.Card"]})
class CreateBoards extends Migration {}

@:railsMigration({timestamp: "20260907000002", className: "CreateTickets", models: ["models.Ticket"]})
class CreateTickets extends Migration {}

class Main {
	static function main() {
		var controller:Class<BoardsController> = BoardsController;
		trace(controller != null);
	}
}
