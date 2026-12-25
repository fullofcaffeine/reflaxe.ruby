package models;

@:railsModel("people")
class Person extends rails.active_record.Base<Person> {
	@:railsColumn
	public var name:String;

	@:railsColumn
	public var passwordDigest:String;

	@:hasOne({inverseOf: "person"})
	public var profile:rails.ActiveRecord.HasOne<Profile>;
}
