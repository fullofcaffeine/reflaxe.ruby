package routes;

import controllers.signal.ReportsController;
import rails.macros.RoutesDsl.*;

// Two routes to one controller give one warning.
@:railsRoutes
class AppRoutes {
	static final routes = {
		get("reports", to(ReportsController, index));
		get("report", to(ReportsController, show));
	};
}
