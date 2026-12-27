package models;

import rails.ActiveRecord.HasMany;
import rails.ActiveRecord.HasOne;
import rails.active_record.NestedValues;
import rails.active_support.TimeWithZone;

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
	@:acceptsNestedAttributes({allowDestroy: true, rejectIf: "allBlank", limit: 3})
	public var cards:HasMany<Card>;

	@:hasOne
	@:acceptsNestedAttributes({updateOnly: true, rejectIf: withoutColor})
	public var cover:HasOne<Cover>;

	function withoutColor(values:NestedValues<Cover>):Bool {
		return values.isBlank(Cover.f.color);
	}
}
