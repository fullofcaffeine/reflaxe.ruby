package routes;

import controllers.NotesController;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		get("action", to(NotesController, action));
		get("model", to(NotesController, model));
		get("helper", to(NotesController, helper));
		get("view", to(NotesController, view));
	};
}
