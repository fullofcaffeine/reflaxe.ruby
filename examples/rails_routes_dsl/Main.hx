import routes.AppRoutes;

// Rails example: routes written in Haxe (`routes/AppRoutes.hx`).
//
// Mistake prevented: a route that points to an action the controller does not
// have.
// In plain Rails (general knowledge): `rails routes` lists the route, and the
// request fails with `AbstractController::ActionNotFound`.
// Try it: in `AppRoutes`, change `root(to(PostsController, index))` to
// `root(to(PostsController, indx))`
// -> to references missing controller action "indx".
// Negative fixtures: the `expectInvalidRouteDslFailure` cases in
// `scripts/ci/routes-dsl-smoke.js`.
// Rails output: `config/routes.rb` and `.railshx/routes.haxe.json`.
class Main {
	static function main() {
		// This fixture exists for compiler snapshots: importing AppRoutes forces
		// the @:railsRoutes class to be compiled, but no runtime router object is
		// emitted. Rails receives a normal config/routes.rb artifact instead.
		var routes:Class<AppRoutes> = AppRoutes;
		Sys.println(routes != null);
	}
}
