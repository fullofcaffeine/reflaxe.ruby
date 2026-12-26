import rails.macros.RoutesDsl.*;

@:railsController
class PostsController extends rails.action_controller.Base {
	public function index():Void {}
}

@:railsRoutes
class AppRoutes {
	static final routes = {
		redirect("old/:slug", "/posts/%{slgu}");
	};
}

class Main {
	static function main() {}
}
