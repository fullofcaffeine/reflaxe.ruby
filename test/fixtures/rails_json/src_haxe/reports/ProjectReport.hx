package reports;

import haxe.DynamicAccess;
import models.Project;
import rails.macros.ControllerDsl.asJson;
import shared.ProjectJson;
import shared.Stage;

/** `asJson` gives an ordinary typed value, so a class without a controller can use it. **/
class ProjectReport {
	public static function page():ProjectPageJson {
		var projects = asJson(Project.order(Project.f.title.asc()), ProjectJson);
		var counts = new DynamicAccess<Int>();
		counts["open"] = projects.filter(project -> project.stage == Open).length;
		return {projects: projects, total: projects.length, counts: counts};
	}
}
