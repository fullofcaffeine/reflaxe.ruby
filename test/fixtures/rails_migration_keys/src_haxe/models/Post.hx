package models;

import billing.Account;
import rails.ActiveRecord.BelongsTo;

// Each association has a key or a table that Rails cannot derive from its name.
@:railsModel("posts")
class Post extends rails.active_record.Base<Post> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	// The key of `user` has another name than `user_id`.
	@:railsColumn({index: true})
	public var ownerId:Int;

	// One review for each reviewer: the index is unique.
	@:railsColumn({index: true, unique: true})
	public var reviewerId:Null<Int>;

	@:railsColumn
	public var parentId:Null<Int>;

	// `t.references` cannot make this name, because it does not end in `_id`.
	@:railsColumn
	public var editorRef:Null<Int>;

	@:railsColumn
	public var paperId:Null<String>;

	@:railsColumn
	public var accountId:Null<Int>;

	@:belongsTo({foreignKey: "ownerId"})
	public var user:BelongsTo<User>;

	@:belongsTo({optional: true})
	public var reviewer:BelongsTo<User>;

	@:belongsTo({optional: true, className: "Post"})
	public var parent:BelongsTo<Post>;

	@:belongsTo({optional: true, foreignKey: "editorRef"})
	public var editor:BelongsTo<User>;

	@:belongsTo({optional: true, primaryKey: "id"})
	public var paper:BelongsTo<Paper>;

	@:belongsTo({optional: true})
	public var account:BelongsTo<Account>;
}
