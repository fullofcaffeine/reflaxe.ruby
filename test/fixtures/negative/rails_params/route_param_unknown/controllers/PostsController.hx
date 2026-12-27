package controllers;

import models.Post;
import rails.macros.ControllerDsl.*;

@:railsController
class PostsController extends rails.action_controller.Base {
	static final lifecycle = {
		// Covers `index`, whose route has no record.
		beforeAction(loadPost, {except: [comments, publish, report]});
		// Covers only actions with an `:id`.
		beforeAction(checkPost, {only: [show, update]});
	};

	var post:Null<Post>;

	public function index() {}

	public function show() {}

	public function update() {}

	public function publish() {
		render({plain: params().route("idd")});
	}

	// Rails calls the key of the outer record `:post_id` here.
	public function comments() {
		renderComments();
	}

	public function report() {
		render({plain: params().route("year")});
	}

	function loadPost():Void {
		post = Post.find(params().route("id"));
	}

	function checkPost():Void {
		post = Post.find(params().route("id"));
	}

	function renderComments():Void {
		render({plain: params().route("post_id")});
		render({plain: params().route("id")});
	}
}
