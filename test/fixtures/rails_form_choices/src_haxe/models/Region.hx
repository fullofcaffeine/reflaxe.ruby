package models;

@:railsModel("regions")
class Region extends rails.active_record.Base<Region> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var name:String;

	@:hasMany({inverseOf: "region"})
	public var cities:rails.ActiveRecord.HasMany<City>;
}
