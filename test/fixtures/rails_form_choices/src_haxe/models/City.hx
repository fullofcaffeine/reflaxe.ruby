package models;

@:railsModel("cities")
class City extends rails.active_record.Base<City> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var name:String;

	@:railsColumn
	public var nickname:Null<String>;

	@:railsColumn
	public var regionId:Null<Int>;

	@:belongsTo({optional: true, foreignKey: "regionId", inverseOf: "cities"})
	public var region:rails.ActiveRecord.BelongsTo<Region>;

	public function fullName():String {
		return name + "!";
	}
}
