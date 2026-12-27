import rails.action_controller.Base;

@:railsController
class PagesController extends Base {
	static final lifecycle = [];

	public function show() {
		var name = "id";
		render({plain: params().route(name)});
	}
}

class Main {
	static function main() {
		var controller:PagesController = null;
	}
}
