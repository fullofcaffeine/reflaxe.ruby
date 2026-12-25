package routes;

import controllers.NotesController;
import controllers.admin.NotesController as AdminNotesController;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		get("notes", to(NotesController, index));
		get("report", to(NotesController, report));
		get("admin/notes", to(AdminNotesController, index));
	};
}
