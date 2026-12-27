import controllers.ApplicationController;
import controllers.ProjectsController;
import models.Person;
import models.Profile;
import models.Project;
import models.Task;
import reports.ProjectReport;
import routes.AppRoutes;
import shared.ProjectApi;

// A JSON API whose responses are typedefs. `scripts/ci/rails-json.js` runs it in
// Rails, and `client/ProjectClient.hx` reads the responses with the same typedefs.
@:rubyNoEmit
class Main {
	static function main() {
		var kept:Array<Class<Any>> = [
			ApplicationController,
			ProjectsController,
			Person,
			Profile,
			Project,
			Task,
			ProjectReport,
			ProjectApi
		];
		Sys.println(kept.length);
		var routes:Class<AppRoutes> = null;
		Sys.println(routes == null);
	}
}
