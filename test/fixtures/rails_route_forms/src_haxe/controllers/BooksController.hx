package controllers;

@:railsController
class BooksController extends ApplicationController {
	public function index():Void {
		render({plain: "books"});
	}

	public function show():Void {
		render({plain: "book " + params().route("id")});
	}
}
