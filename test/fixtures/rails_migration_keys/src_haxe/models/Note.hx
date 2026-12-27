package models;

// `heading` was `title` when `CreateNotes` and `IndexNoteTitles` ran.
@:railsModel("notes")
@:railsTimestamps
class Note extends rails.active_record.Base<Note> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({index: true})
	public var heading:String;

	@:railsColumn
	public var body:String;

	@:railsColumn
	public var slug:String;
}
