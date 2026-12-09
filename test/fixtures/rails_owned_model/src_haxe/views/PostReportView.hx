package views;

import models.Post;
import rails.action_view.HtmlNode;

typedef PostReportLocals = {
	var posts:Array<Post>;
	var publishedCount:Int;
}

// HHX view over a Rails-owned model.
//
// Type safety: `post.title` and `post.headline()` are checked against the
// `models.Post` contract; a renamed column fails here at compile time.
// Ruby/Rails output: `app/views/post_reports/index.html.erb`, which reads the
// Rails model through its ordinary attribute readers.

@:railsTemplate("post_reports/index")
@:railsTemplateAst("render")
class PostReportView {
	public static function render(locals:PostReportLocals):HtmlNode {
		return <section class="post-report">
			<p>${locals.publishedCount}</p>
			<ul>
				<for ${post in locals.posts}>
					<li>
						<strong>${post.title}</strong>
						<span>${post.headline()}</span>
					</li>
				</for>
			</ul>
		</section>;
	}
}
