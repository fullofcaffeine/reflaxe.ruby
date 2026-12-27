package routes;

import app.auth.UserAuth;
import controllers.ChatMessagesController;
import controllers.SessionsController;
import controllers.TodosController;
import controllers.UsersController;
import devisehx.routes.DeviseRouteGroup.*;
import devisehx.routes.DeviseRoutes;
import models.ChatMessage;
import models.Todo;
import models.User;
import rails.macros.RoutesDsl.*;

// Try it: change `to(TodosController, completed)` to `to(TodosController,
// completd)`. Haxe stops with `to references missing controller action
// "completd"`. Rails reports `ActionNotFound` when a user opens the URL.
@:railsRoutes
class AppRoutes {
	static final routes = {
		DeviseRoutes.deviseFor(UserAuth.scope, {only: [Sessions]});
		root(to(TodosController, index));
		resources(Todo, TodosController, {only: [index, create]}, {
			collection({
				get("completed", to(TodosController, completed));
			});
			member({
				patch("complete", to(TodosController, complete));
			});
		});
		resources(ChatMessage, ChatMessagesController, {only: [index, create]});
		resources(User, UsersController, {only: [index, create, update, destroy]});
		post("guest", to(SessionsController, createGuest), {asName: routeName("guest_sign_in")});
		get("reports(/:year)", to(TodosController, optionalReport), {asName: routeName("optional_report")});
		get("files/*path", to(TodosController, file), {asName: routeName("file")});
	};
}
