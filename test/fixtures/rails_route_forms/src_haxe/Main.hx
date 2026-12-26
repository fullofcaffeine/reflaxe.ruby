import controllers.ApplicationController;
import controllers.BooksController;
import controllers.CommentsController;
import controllers.PagesController;
import controllers.admin.ShelvesController;
import routes.AppRoutes;

// `redirect`, `shallow` and `concern`. `scripts/ci/rails-route-forms.js` runs the
// routes in Rails.
@:rubyNoEmit
class Main {
	static function main() {
		var kept:Array<Class<Any>> = [
			ApplicationController,
			BooksController,
			CommentsController,
			PagesController,
			ShelvesController
		];
		Sys.println(kept.length);
		var routes:Class<AppRoutes> = null;
		Sys.println(routes == null);
	}
}
