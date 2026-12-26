package controllers;

@:railsController
class PagesController extends ApplicationController {
	public function index():Void {
		render({plain: "pages of " + params().route("book_id")});
	}

	public function show():Void {
		render({plain: "page " + params().route("id")});
	}
}
