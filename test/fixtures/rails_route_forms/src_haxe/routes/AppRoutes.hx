package routes;

import controllers.BooksController;
import controllers.CommentsController;
import controllers.PagesController;
import controllers.admin.ShelvesController;
import rails.macros.RoutesDsl.*;

@:railsRoutes
class AppRoutes {
	static final routes = {
		redirect("stories/:id", "/books/%{id}");
		redirect("start", "/books?from=start", {status: 302, asName: routeName("start")});
		redirect("help/*topic", "https://example.com/help/%{topic}");
		concern("commentable", {
			resources(resourceName("comments"), CommentsController, {only: [index]});
			member({
				get("history", to(CommentsController, history));
			});
			collection({
				get("recent", to(CommentsController, recent));
			});
		});
		// A page has its own id, so `/pages/:id` does not repeat the book.
		resources(resourceName("books"), BooksController, {only: [index, show], shallow: true, concerns: ["commentable"]}, {
			resources(resourceName("pages"), PagesController, {only: [index, show]}, {
				concerns("commentable");
			});
		});
		namespace("admin", {
			resources(resourceName("books"), ShelvesController, {only: [index], shallow: true}, {
				resources(resourceName("shelves"), ShelvesController, {only: [show, edit]});
			});
		});
	};
}
