package routes;

import controllers.SignalsController;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		get("signals", to(SignalsController, index));
	};
}
