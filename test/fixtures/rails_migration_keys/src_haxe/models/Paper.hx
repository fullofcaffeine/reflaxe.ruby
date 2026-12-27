package models;

/** A key that is not a number: the migration writes `create_table :papers, id: :uuid`. **/
@:railsModel("papers")
class Paper extends rails.active_record.Base<Paper> {
	@:railsColumn({primaryKey: true, dbType: "uuid"})
	public var id:String;

	@:railsColumn
	public var name:String;
}
