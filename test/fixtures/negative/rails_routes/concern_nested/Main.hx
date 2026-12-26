import rails.macros.RoutesDsl.*;

@:railsController
class PostsController extends rails.action_controller.Base {
	public function index():Void {}
}

@:railsRoutes
class AppRoutes {
	static final routes = {
		namespace("admin", {
			concern("listed", {
				get("list", to(PostsController, index));
			});
		});
	};
}

class Main {
	static function main() {}
}
