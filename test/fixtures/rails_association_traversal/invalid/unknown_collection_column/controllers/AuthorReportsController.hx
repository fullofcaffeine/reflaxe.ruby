package controllers;

import models.Author;
import models.Post;

// Invalid: `isPublishd` is not a column of `models.Post`.
@:nullSafety(Strict)
@:railsController
class AuthorReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function show():Void {
		var author = Author.find(1);
		render({plain: Std.string(author.posts.where({isPublishd: true}).count())});
	}
}
