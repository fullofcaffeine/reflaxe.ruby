package models;

import rails.ActiveRecord.BelongsTo;

typedef CardStep = {
	var title:String;
	var ?dueOn:String;
	var ?tags:Array<String>;
	var ?extra:{};
	var ?parts:Array<{partName:String, count:Int}>;
}

@:railsModel("cards")
class Card extends rails.active_record.Base<Card> {
	@:railsColumn
	public var boardId:Null<Int>;

	@:belongsTo({optional: true})
	public var board:BelongsTo<Board>;

	@:railsColumn({dbType: "json"})
	public var data:Null<{}>;

	/** An array of objects. The keys of a JSON value keep their Haxe names. **/
	@:railsColumn({dbType: "json"})
	public var steps:Null<Array<CardStep>>;

	@:railsColumn
	public var day:Null<ruby.Date>;
}
