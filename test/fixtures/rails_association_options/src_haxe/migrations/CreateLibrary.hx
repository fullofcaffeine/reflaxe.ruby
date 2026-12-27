package migrations;

import rails.migration.Migration;

// The tables come from the models. `Comment.commentable` becomes one
// `t.references ..., polymorphic: true`. `Post.author` stays a plain String
// column, because its key does not hold the `id` of an author.
@:railsMigration({
	timestamp: "20260301000000",
	className: "CreateLibrary",
	version: "7.1",
	models: [
		"models.Author",
		"models.Post",
		"models.Photo",
		"models.License",
		"models.Comment"
	]
})
class CreateLibrary extends Migration {}
