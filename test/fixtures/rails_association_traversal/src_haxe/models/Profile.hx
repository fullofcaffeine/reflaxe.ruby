package models;

@:railsModel("profiles")
class Profile extends rails.active_record.Base<Profile> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var bio:String;

	@:railsColumn({index: true})
	public var authorId:Int;

	@:belongsTo({foreignKey: "authorId", inverseOf: "profile"})
	public var author:rails.ActiveRecord.BelongsTo<Author>;
}
