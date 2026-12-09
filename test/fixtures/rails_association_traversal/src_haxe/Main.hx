import controllers.AuthorReportsController;
import reports.PostDigest;
import views.AuthorReportView;

// Fixture: typed association traversal.
//
// Demonstrates: association readers of `@:railsModel` classes carry the
// target model type. `post.author.name` reads a `@:belongsTo`,
// `author.posts.where(...)` queries a `@:hasMany`, and `<for>` iterates it.
// Mistake prevented: a misspelled attribute on the far side of an association
// (`post.author.nmae`), an unknown column in `author.posts.where(...)`, and a
// read through an association that Rails can return `nil` from.
// In plain Rails (general knowledge): `NoMethodError` when the line runs; for
// a `nil` association, only for the rows that have no associated record.
// Negative fixtures: `test/fixtures/rails_association_traversal/invalid/*`,
// run by `scripts/ci/rails-association-traversal-smoke.js`.
// Ruby output: plain association calls (`post.author.name`,
// `author.posts.where(is_published: true)`, `author.posts.each do |post|`).
class Main {
	static function main() {
		var controller:AuthorReportsController = null;
		Sys.println(controller == null);
		// Keeps `PostDigest` in the build; `runtime.rb` calls its methods.
		var titles = PostDigest.titles;
		Sys.println(titles != null);
	}
}
