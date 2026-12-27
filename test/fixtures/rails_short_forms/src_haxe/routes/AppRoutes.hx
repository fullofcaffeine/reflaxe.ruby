package routes;

import controllers.DocumentsController;
import models.Document;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		scope("/folders/:folder_id", {asName: routeName("folder")}, {
			resources(Document, DocumentsController, {only: [index, show, create]});
		});
		get("archive(/:year)", to(DocumentsController, archive));
	};
}
