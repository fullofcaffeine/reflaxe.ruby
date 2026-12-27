package models;

@:railsModel("others")
class Other extends rails.active_record.Base<Other> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var note:String;
}
