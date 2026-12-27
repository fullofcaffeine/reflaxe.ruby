package models;

@:railsModel("entries")
class Entry extends rails.active_record.Base<Entry> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var title:String;
}
