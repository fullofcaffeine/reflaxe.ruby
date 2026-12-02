package models;

// Emits `app/models/owned_note.rb`.
@:railsModel("owned_notes")
class OwnedNote extends rails.active_record.Base<OwnedNote> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var title:String;
}
