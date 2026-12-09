package controllers;

import models.Author;
import models.Post;

// Invalid: a `has_many` reader is a relation, not one record.
@:nullSafety(Strict)
@:railsController
class AuthorReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function show():Void {
		var author = Author.find(1);
		render({plain: author.posts.title});
	}
}
