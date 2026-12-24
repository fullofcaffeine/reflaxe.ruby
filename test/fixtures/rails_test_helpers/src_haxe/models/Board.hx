package models;

import rails.ActiveRecord.HasMany;
import rails.ActiveRecord.HasOne;
import rails.active_support.TimeWithZone;

// The app of the lane adds `accepts_nested_attributes_for`, as a Rails app does.
@:railsModel("boards")
@:railsTimestamps
class Board extends rails.active_record.Base<Board> {
	@:railsColumn({primaryKey: true})
	public var id:Int;

	@:railsColumn
	public var title:Null<String>;

	@:railsColumn({nullable: false, dbType: "datetime"})
	public var createdAt:TimeWithZone;

	@:railsColumn({nullable: false, dbType: "datetime"})
	public var updatedAt:TimeWithZone;

	@:hasMany
	public var cards:HasMany<Card>;

	@:hasOne
	public var cover:HasOne<Cover>;
}
