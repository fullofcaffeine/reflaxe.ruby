package models;

@:railsModel("folders")
class Folder extends rails.active_record.Base<Folder> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var name:String;

	@:hasMany({foreignKey: "folderId", inverseOf: "folder"})
	public var documents:rails.ActiveRecord.HasMany<Document>;
}
