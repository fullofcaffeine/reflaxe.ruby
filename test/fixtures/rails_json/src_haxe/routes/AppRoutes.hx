package routes;

import controllers.ProjectsController;
import models.Project;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		get("rows", to(ProjectsController, rows));
		get("latest", to(ProjectsController, latest));
		resources(Project, ProjectsController, {only: [index, show, create]});
	};
}
