import rails.macros.RoutesDsl.*;

@:railsController
class PostsController extends rails.action_controller.Base {
	public function index():Void {}
}

@:railsRoutes
class AppRoutes {
	static final routes = {
		redirect("old", "/posts", {status: 200});
	};
}

class Main {
	static function main() {}
}
