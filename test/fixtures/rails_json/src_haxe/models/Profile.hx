package models;

@:railsModel("profiles")
class Profile extends rails.active_record.Base<Profile> {
	@:railsColumn
	public var city:String;

	@:railsColumn
	public var personId:Int;

	@:belongsTo({inverseOf: "profile"})
	public var person:rails.ActiveRecord.BelongsTo<Person>;
}
