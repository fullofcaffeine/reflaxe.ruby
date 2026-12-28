package models;

import rails.ActiveRecord.HasMany;

@:railsModel("boards")
class Board extends rails.active_record.Base<Board> {
	@:railsColumn({nullable: false})
	public var title:String;

	@:hasMany({inverseOf: "board"})
	public var cards:HasMany<Card>;
}
