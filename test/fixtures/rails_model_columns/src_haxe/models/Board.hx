package models;

import rails.ActiveRecord.HasMany;
import rails.active_support.TimeWithZone;

@:railsModel("boards")
@:railsTimestamps
class Board extends rails.active_record.Base<Board> {
	@:railsColumn
	public var title:Null<String>;

	/** Not in a permit list: a request must not set it. **/
	@:railsColumn({dbType: "json"})
	public var secrets:Null<BoardPrefs>;

	@:railsColumn({dbType: "json"})
	public var prefs:Null<BoardPrefs>;

	@:railsColumn({dbType: "json"})
	public var steps:Null<Array<BoardStep>>;

	@:railsColumn({dbType: "json"})
	public var viewState:Null<BoardPrefs>;

	/** An array that is not JSON: Rails writes one record for each id. **/
	@:railsExternalAttribute
	public var cardIds:Array<Int>;

	/** The migration writes these two columns once, with `t.timestamps`. **/
	@:railsColumn({nullable: false, dbType: "datetime"})
	public var createdAt:TimeWithZone;

	@:railsColumn({nullable: false, dbType: "datetime"})
	public var updatedAt:TimeWithZone;

	@:hasMany
	@:acceptsNestedAttributes
	public var cards:HasMany<Card>;
}

typedef BoardPrefs = {
	?theme:String,
	?fontSize:Int
}

typedef BoardStep = {
	name:String
}
