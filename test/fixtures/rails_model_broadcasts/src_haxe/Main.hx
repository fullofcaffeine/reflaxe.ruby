import models.Board;
import models.Card;
import models.Comment;
import models.Notice;
import rails.migration.Migration;
import views.BoardView;

@:railsMigration({
	timestamp: "20261227000001",
	className: "CreateBoards",
	models: ["models.Board", "models.Card", "models.Comment", "models.Notice"]
})
class CreateBoards extends Migration {}

// Models that send a page refresh after a commit, and a page that listens. The
// snapshot `rails_model_broadcasts` has the text; `npm run test:turbo-streams`
// compares the streams of both sides in Rails.

@:rubyNoEmit
class Main {
	static function main() {}
}
