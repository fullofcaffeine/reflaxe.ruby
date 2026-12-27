package models;

import rails.ActiveRecord.BelongsTo;

// The polymorphic side. The type of `commentable` is an interface, so
// `comment.commentable = author` does not compile: `Author` does not
// implement it. `counterCache` and `touch` need columns on every target, which
// the compiler checks at each `as: "commentable"`.
@:railsModel("comments")
@:railsTimestamps
class Comment extends rails.active_record.Base<Comment> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var body:String;

	@:railsColumn
	public var commentableId:Int;

	@:railsColumn
	public var commentableType:String;

	@:belongsTo({polymorphic: true, counterCache: true, touch: true})
	public var commentable:BelongsTo<Commentable>;
}
