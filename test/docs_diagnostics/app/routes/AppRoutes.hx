package routes;

import controllers.HomeController;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		root(to(HomeController, index));
	};
}
