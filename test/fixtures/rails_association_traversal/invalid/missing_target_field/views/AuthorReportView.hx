package views;

import models.Author;
import models.Post;
import rails.action_view.HtmlNode;

typedef AuthorReportLocals = {
	var author:Author;
	var recent:Array<Post>;
	var publishedCount:Int;
	var mergedCount:Int;
}

// Invalid: `nmae` is not a field of `models.Author`.
// HHX view that reads through associations.
//
// Type safety: `post.author.name` is checked against `models.Author`, and the
// `<for>` binder over `locals.author.posts` is a `Post`.
// Try it: change `post.author.name` to `post.author.nmae`
// -> models.Author has no field nmae
// Ruby/Rails output: `<%= post.author.name %>` and
// `<% author.posts.each do |post| %>` in `author_reports/index.html.erb`.

@:railsTemplate("author_reports/index")
@:railsTemplateAst("render")
class AuthorReportView {
	public static function render(locals:AuthorReportLocals):HtmlNode {
		return <section class="author-report">
			<h1>${locals.author.name}</h1>
			<p>${locals.publishedCount} published, ${locals.mergedCount} listed</p>
			<ul class="own-posts">
				<for ${post in locals.author.posts}>
					<li>${post.title}</li>
				</for>
			</ul>
			<ul class="recent-posts">
				<for ${post in locals.recent}>
					<li>
						<strong>${post.author.nmae}</strong>
						<span>${post.title}</span>
					</li>
				</for>
			</ul>
		</section>;
	}
}
