package models;

@:railsModel("trips")
class Trip extends rails.active_record.Base<Trip> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var cityId:Int;

	@:belongsTo({foreignKey: "cityId", optional: false})
	public var city:rails.ActiveRecord.BelongsTo<City>;

	@:railsColumn
	public var returnCityId:Null<Int>;

	@:railsColumn({defaultValue: 0})
	@:railsEnum({values: {slow: 0, in_between: 1, fast: 2}})
	public var pace:Pace;

	@:railsColumn({dbType: "integer"})
	public var rating:Rating;

	@:railsColumn
	public var size:String;

	@:railsColumn
	public var nights:Int;
}
