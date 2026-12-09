package controllers;

import models.Author;
import models.Post;

// Invalid: a `has_one` reader returns `nil` when no row exists.
// The read needs a null check first.
@:nullSafety(Strict)
@:railsController
class AuthorReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function show():Void {
		var author = Author.find(1);
		render({plain: author.profile.bio});
	}
}
