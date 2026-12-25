import controllers.ApplicationController;
import controllers.BoardsController;
import models.Board;
import models.Card;
import routes.AppRoutes;
import stats.BoardStats;
import views.boards.CardView;
import views.boards.IndexView;

// An app that caches values and parts of a page. `scripts/ci/rails-cache.js`
// runs it in Rails.
@:rubyNoEmit
class Main {
	static function main() {
		var kept:Array<Class<Any>> = [
			ApplicationController,
			BoardsController,
			Board,
			Card,
			BoardStats,
			CardView,
			IndexView
		];
		Sys.println(kept.length);
		var routes:Class<AppRoutes> = null;
		Sys.println(routes == null);
	}
}
