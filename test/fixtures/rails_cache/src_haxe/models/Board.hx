package models;

@:railsModel("boards")
@:railsTimestamps
class Board extends rails.active_record.Base<Board> {
	@:railsColumn
	public var title:String;

	@:hasMany({inverseOf: "board"})
	public var cards:rails.ActiveRecord.HasMany<Card>;
}
