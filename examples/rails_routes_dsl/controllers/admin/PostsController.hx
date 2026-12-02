package controllers.admin;

// Namespaced controller fixture.
//
// Demonstrates: the packages below `controllers` become the Rails namespace.
// Type safety: routes reference this class by type (`to(AdminPostsController,
// audit)`), so it cannot be confused with `controllers.PostsController`.
// Ruby output: `class Admin::PostsController < ApplicationController` in
// `app/controllers/admin/posts_controller.rb`, the file Zeitwerk expects.
@:railsController
class PostsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function audit():Void {}
}
