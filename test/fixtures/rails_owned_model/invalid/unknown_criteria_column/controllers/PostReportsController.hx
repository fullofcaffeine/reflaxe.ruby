package controllers;

import models.Post;

// Negative fixture for scripts/ci/rails-owned-model-smoke.js. This file replaces
// the same module of ../../src_haxe and must not compile.
// Expected: the criteria object has a field that models.Post does not declare.
@:railsController
class PostReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {
		var posts = Post.where({isPublishd: true}).toArray();
	}
}
