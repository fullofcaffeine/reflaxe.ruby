package models;

import rails.ActiveRecord.BelongsTo;
import rails.ActiveRecord.HasMany;
import rails.ActiveRecord.HasOne;

@:railsModel("volumes")
extern class Book extends rails.active_record.Base<Book> {
	@:railsColumn({nullable: false})
	public var title:String;

	@:railsColumn({nullable: false})
	public var subtitle:String;

	@:railsColumn
	public var pages:Null<Int>;

	@:railsColumn
	public var authorId:Null<Int>;

	@:railsColumn
	public var editorId:Null<Int>;

	@:railsColumn
	public var writerId:Null<Int>;

	@:belongsTo
	public var author:BelongsTo<Author>;

	@:belongsTo
	public var editor:BelongsTo<Shelf>;

	@:belongsTo({foreignKey: "editorId", optional: true})
	public var writer:BelongsTo<Author>;

	@:hasMany
	public var notes:HasMany<Note>;

	@:hasMany
	public var chapters:HasMany<Shelf>;
}
