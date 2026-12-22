package controllers;

import models.Comment;
import models.Post;
import rails.action_view.Template;
import rails.macros.ParamsMacro;
import rails.macros.ViewMacro;
import views.PostReportView;
import views.PostReportView.PostReportLocals;

// Haxe-owned controller over Rails-owned models.
//
// Demonstrates: typed criteria, `Post.f.*` field refs, `Post.a.*` association
// refs, typed create attributes, and strong params derived from field refs,
// all against models whose Ruby files stay Rails-owned.
// Ruby output: ordinary ActiveRecord calls on the `Post` and `Comment`
// constants. No `app/models/*.rb` is emitted.
@:railsController
class PostReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {
		var posts = Post.where({isPublished: true}).includes(Post.a.comments).order(Post.f.title.asc()).limit(20).toArray();
		// Compatibility: `Template.of` carries the view's locals type, so new code
		// writes no ascription. Apps written before that have one, and this call
		// keeps it to prove that such code still compiles to the same Ruby.
		ViewMacro.renderTemplate(this, (Template.of(PostReportView) : Template<PostReportLocals>), {
			posts: posts,
			publishedCount: Post.where({isPublished: true}).count()
		});
	}

	public function show():Void {
		var post = Post.find(1);
		var draft = Post.findBy({title: post.headline(), isPublished: false});
		var authors = Comment.where({postId: post.id}).pluck(Comment.f.author);
		if (draft != null && authors.length > 0) {
			draft.update({isPublished: true});
		}
	}

	public function create():Void {
		var attrs = ParamsMacro.requirePermit(this.params(), Post.railsParamKey, [Post.f.title, Post.f.body]);
		var post = Post.create(attrs);
		post.update({isPublished: true});
		Comment.create({postId: post.id, author: "editor"});
	}
}
