package controllers;

import models.Author;
import models.Post;

// Invalid: `reviewer` is `optional: true`, so Rails can return `nil`.
// The read needs a null check first.
@:nullSafety(Strict)
@:railsController
class AuthorReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function show():Void {
		var post = Post.find(1);
		render({plain: post.reviewer.name});
	}
}
