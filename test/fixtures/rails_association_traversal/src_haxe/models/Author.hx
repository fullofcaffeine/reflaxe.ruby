package models;

// `posts` is a typed `Post` relation; `profile` is `Null<Profile>`, because a
// `has_one` reader returns `nil` when no row points at the author.
@:railsModel("authors")
class Author extends rails.active_record.Base<Author> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var name:String;

	@:hasMany({dependent: "destroy", inverseOf: "author"})
	public var posts:rails.ActiveRecord.HasMany<Post>;

	@:hasOne({inverseOf: "author"})
	public var profile:rails.ActiveRecord.HasOne<Profile>;
}
