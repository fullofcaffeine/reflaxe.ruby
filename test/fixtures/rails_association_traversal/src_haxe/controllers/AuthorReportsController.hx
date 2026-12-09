package controllers;

import models.Author;
import models.Post;
import rails.action_view.Template;
import rails.macros.ViewMacro;
import views.AuthorReportView;
import views.AuthorReportView.AuthorReportLocals;

// Controller code that reads through associations.
//
// `@:nullSafety(Strict)` makes Haxe track `Null<T>` values. The readers of an
// optional `belongs_to` and of a `has_one` are `Null<T>`, so this class does
// not compile unless it checks them before it reads a field.
// Ruby output: plain association calls; the null checks are the `nil?` tests
// that the source wrote.
@:nullSafety(Strict)
@:railsController
class AuthorReportsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {
		var author = Author.find(1);
		// A `has_many` reader is the target model's typed relation.
		var published = author.posts.where({isPublished: true}).order(Post.f.title.asc());
		// Same type as `Post.published()`, so the two relations merge.
		var merged = author.posts.merge(Post.published()).limit(5);
		ViewMacro.renderTemplate(this, (Template.of(AuthorReportView) : Template<AuthorReportLocals>), {
			author: author,
			recent: Post.includes(Post.a.author).order(Post.f.id.desc()).limit(10).toArray(),
			publishedCount: published.count(),
			mergedCount: merged.size()
		});
	}

	public function show():Void {
		var post = Post.find(1);
		// Required `belongs_to`: no null check is needed.
		var authorName:String = post.author.name;
		// Optional `belongs_to`: `reviewer` is `Null<Author>`.
		var reviewer = post.reviewer;
		var reviewerName = reviewer == null ? "unreviewed" : reviewer.name;
		// `has_one`: `profile` is `Null<Profile>`.
		var profile = post.author.profile;
		var bio = profile == null ? "" : profile.bio;
		// A Haxe `for` over a relation emits `post.author.posts.each do |other|`;
		// `continue` is Ruby `next`. See `reports.PostDigest` for `break`/`return`.
		var titles:Array<String> = [];
		for (other in post.author.posts) {
			if (other.id == post.id) {
				continue;
			}
			titles.push(other.title);
		}
		var isFirst = post.author.posts.isEmpty();
		render({plain: isFirst ? authorName : [authorName, reviewerName, bio].concat(titles).join(" / ")});
	}
}
