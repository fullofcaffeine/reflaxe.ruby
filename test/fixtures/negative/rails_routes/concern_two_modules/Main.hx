import rails.macros.RoutesDsl.*;

@:railsController
class PostsController extends rails.action_controller.Base {
	public function index():Void {}
}

@:railsRoutes
class AppRoutes {
	static final routes = {
		concern("listed", {
			get("list", to(PostsController, index));
		});
		resources(resourceName("posts"), PostsController, {only: [index], concerns: ["listed"]});
		namespace("admin", {
			resources(resourceName("posts"), PostsController, {only: [index], concerns: ["listed"]});
		});
	};
}

class Main {
	static function main() {}
}
