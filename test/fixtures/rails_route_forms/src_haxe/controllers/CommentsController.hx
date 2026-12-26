package controllers;

/** The routes of the concern: the same actions for books and for pages. **/
@:railsController
class CommentsController extends ApplicationController {
	public function index():Void {
		var book = params().get("book_id");
		render({plain: book == null ? "comments of page " + params().get("page_id") : "comments of book " + book});
	}

	public function history():Void {
		render({plain: "history of " + params().route("id")});
	}

	public function recent():Void {
		render({plain: "recent"});
	}
}
