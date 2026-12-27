package controllers.admin;

@:railsController
class ShelvesController extends controllers.ApplicationController {
	public function index():Void {
		render({plain: "admin books"});
	}

	public function show():Void {
		render({plain: "shelf " + params().route("id")});
	}

	public function edit():Void {
		render({plain: "edit shelf " + params().route("id")});
	}
}
