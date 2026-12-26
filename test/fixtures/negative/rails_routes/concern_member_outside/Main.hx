import rails.macros.RoutesDsl.*;

@:railsController
class PostsController extends rails.action_controller.Base {
	public function index():Void {}
}

@:railsRoutes
class AppRoutes {
	static final routes = {
		concern("listed", {
			member({
				get("list", to(PostsController, index));
			});
		});
		concerns("listed");
	};
}

class Main {
	static function main() {}
}
