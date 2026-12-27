package routes;

import controllers.RoomsController;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		resources(resourceName("rooms"), RoomsController, {only: [show]});
	};
}
