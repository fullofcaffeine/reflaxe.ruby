package models;

import rails.ActiveRecord.HasMany;
import rails.ActiveRecord.HasOne;
import rails.ActiveStorage.One;

@:railsModel("authors")
extern class Author extends rails.active_record.Base<Author> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({nullable: false})
	public var name:String;

	// `alias_attribute` in Ruby.
	@:railsColumn({nullable: false})
	public var penName:String;

	// `attribute` in Ruby, without a column.
	@:railsColumn
	public var score:Null<Int>;

	@:hasMany
	public var books:HasMany<Book>;

	// A concern declares this one.
	@:hasMany({as: "subject"})
	public var notes:HasMany<Note>;

	// `has_and_belongs_to_many` in Ruby gives the same relation.
	@:hasMany
	public var shelves:HasMany<Shelf>;

	@:hasOne({foreignKey: "writerId"})
	public var firstBook:HasOne<Book>;

	@:hasOneAttached
	public var portrait:One<Author>;
}
