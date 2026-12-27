package models;

import rails.ActiveRecord.HasMany;

// The `has_many` side of an association over a key that is not `id`.
// `counterCache: true` here makes `author.posts.size()` read `posts_count`.
@:railsModel("authors")
@:railsTimestamps
class Author extends rails.active_record.Base<Author> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({index: true, unique: true})
	public var handle:String;

	@:railsColumn({defaultValue: 0})
	public var postsCount:Int;

	@:railsColumn({dbType: "datetime"})
	public var lastPostAt:Null<rails.active_support.TimeWithZone>;

	@:hasMany({
		primaryKey: "handle",
		foreignKey: "authorHandle",
		inverseOf: "author",
		counterCache: true
	})
	public var posts:HasMany<Post>;

	// No `source`: Rails looks for `comment` and `comments` on `Post`.
	@:hasMany({through: "posts"})
	public var comments:HasMany<Comment>;
}
