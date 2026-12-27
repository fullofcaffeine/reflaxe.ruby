package models;

import rails.ActiveRecord.BelongsTo;
import rails.ActiveRecord.HasMany;

@:railsModel("posts")
@:railsTimestamps
class Post extends rails.active_record.Base<Post> implements Commentable {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var title:String;

	// A String key, because `primaryKey` names the String column `Author.handle`.
	@:railsColumn({index: true})
	public var authorHandle:String;

	@:railsColumn({defaultValue: 0})
	public var commentsCount:Int;

	@:belongsTo({
		primaryKey: "handle",
		foreignKey: "authorHandle",
		inverseOf: "posts",
		counterCache: true,
		touch: "lastPostAt"
	})
	public var author:BelongsTo<Author>;

	@:hasMany({as: "commentable", dependent: "destroy", inverseOf: "commentable"})
	public var comments:HasMany<Comment>;
}
