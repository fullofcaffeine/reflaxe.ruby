import rails.action_controller.Status;
import rails.macros.ControllerDsl.*;
import views.PostView;

@:railsController
class PostsController extends rails.action_controller.Base {
	public function wrongLocal() {
		renderView(PostView, {titel: "typo"});
	}

	public function noLocals() {
		renderView(PostView);
	}

	public function wrongOption() {
		renderView(PostView, {title: "ok"}, {stauts: Status.ok});
	}

	public function wrongLayout() {
		renderView(PostView, {title: "ok"}, {layout: String});
	}

	public function notAView() {
		renderView(String, {title: "ok"});
	}
}

class Main {
	static function main() {}
}
