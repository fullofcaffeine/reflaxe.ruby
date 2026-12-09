import controllers.PostReportsController;
import views.PostReportView;

// Fixture: Haxe controllers and views over Rails-owned models.
//
// Demonstrates: `models.Post` and `models.Comment` are `extern` `@:railsModel`
// contracts. The existing Rails app keeps `app/models/post.rb` and
// `app/models/comment.rb`; RailsHx emits no model file and claims none in
// `.railshx/manifest.json`.
// Ruby output: `app/controllers/post_reports_controller.rb` and
// `app/views/post_reports/index.html.erb` only. Both name the Rails classes by
// their normal constants (`Post`, `Comment`).
class Main {
	static function main() {
		var controller:PostReportsController = null;
		Sys.println(controller == null);
	}
}
