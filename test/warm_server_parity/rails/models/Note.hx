package models;

// Emits `app/models/note.rb`.
@:railsModel("notes")
class Note extends rails.active_record.Base<Note> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var title:String;
}
