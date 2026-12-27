package routes;

import controllers.BoardsController;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		get("boards", to(BoardsController, index));
		get("report", to(BoardsController, report));
	};
}
