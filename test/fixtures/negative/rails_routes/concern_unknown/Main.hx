import rails.macros.RoutesDsl.*;

@:railsController
class PostsController extends rails.action_controller.Base {
	public function index():Void {}
}

@:railsRoutes
class AppRoutes {
	static final routes = {
		concern("commentable", {
			get("comments", to(PostsController, index));
		});
		resources(resourceName("posts"), PostsController, {only: [index], concerns: ["comentable"]});
	};
}

class Main {
	static function main() {}
}
