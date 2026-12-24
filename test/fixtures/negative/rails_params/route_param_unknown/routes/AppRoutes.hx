package routes;

import controllers.PostsController;
import models.Post;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		resources(Post, PostsController, {only: [index, show, update]}, {
			member({
				patch("publish", to(PostsController, publish));
			});
			get("comments", to(PostsController, comments));
		});
		get("reports(/:year)", to(PostsController, report));
	};
}
