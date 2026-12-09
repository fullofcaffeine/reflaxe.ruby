package controllers;

import models.Post;

// Negative fixture for scripts/ci/rails-owned-model-smoke.js. This file replaces
// the same module of ../../src_haxe and must not compile.
// Expected: `Post.f` has no field `titel`.
@:railsController
class PostReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {
		var posts = Post.order(Post.f.titel.asc()).toArray();
	}
}
