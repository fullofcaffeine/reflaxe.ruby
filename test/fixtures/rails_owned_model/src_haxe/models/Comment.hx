package models;

import rails.ActiveRecord.BelongsTo;

// Second Rails-owned model contract: the `belongs_to` side of `Post.comments`.
@:railsModel("comments")
extern class Comment extends rails.active_record.Base<Comment> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({nullable: false, dbType: "bigint", index: true})
	public var postId:Int;

	@:railsColumn({nullable: false})
	public var author:String;

	@:belongsTo
	public var post:BelongsTo<Post>;
}
