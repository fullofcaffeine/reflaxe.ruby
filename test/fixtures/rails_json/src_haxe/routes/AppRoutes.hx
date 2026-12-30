package routes;

import controllers.OrdersController;
import controllers.ProjectsController;
import models.Project;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		post("orders", to(OrdersController, create));
		post("orders/many", to(OrdersController, many));
		post("orders/priorities", to(OrdersController, priorities));
		post("orders/rename", to(OrdersController, rename));
		get("rows", to(ProjectsController, rows));
		get("latest", to(ProjectsController, latest));
		get("browse", to(ProjectsController, browse));
		resources(Project, ProjectsController, {only: [index, show, create, destroy]});
	};
}
