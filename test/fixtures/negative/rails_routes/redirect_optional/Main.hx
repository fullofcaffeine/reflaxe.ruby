import rails.macros.RoutesDsl.*;

@:railsController
class PostsController extends rails.action_controller.Base {
	public function index():Void {}
}

@:railsRoutes
class AppRoutes {
	static final routes = {
		redirect("old(/:id)", "/posts/%{id}");
	};
}

class Main {
	static function main() {}
}
