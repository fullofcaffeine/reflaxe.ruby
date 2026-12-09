package models;

// `author` is required (the Rails default), so its type is `Author`.
// `reviewer` is `optional: true`, so its type is `Null<Author>`.
@:railsModel("posts")
class Post extends rails.active_record.Base<Post> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var title:String;

	@:railsColumn({defaultValue: false})
	public var isPublished:Bool;

	@:railsColumn({index: true})
	public var authorId:Int;

	@:railsColumn({nullable: true, index: true})
	public var reviewerId:Null<Int>;

	@:belongsTo({foreignKey: "authorId", inverseOf: "posts"})
	public var author:rails.ActiveRecord.BelongsTo<Author>;

	@:belongsTo({optional: true, foreignKey: "reviewerId", className: "Author"})
	public var reviewer:rails.ActiveRecord.BelongsTo<Author>;

	@:railsScope
	public static function published() {
		return Post.where({isPublished: true});
	}
}
