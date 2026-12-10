package family;

// Associated model of `family.Child` in both directions. Its nested criteria
// for `children` come from the source of `family/Child.hx`, including the
// private `Grade` column.
@:railsModel("parents")
class Parent extends rails.active_record.Base<Parent> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var name:String;

	@:hasMany({inverseOf: "parent"})
	public var children:rails.ActiveRecord.HasMany<Child>;
}
