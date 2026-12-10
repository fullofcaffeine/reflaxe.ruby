package family;

// Names `family.Child` in one direction only, so `Child` is fully built when
// this model reads its columns: the nested criteria come from the built class,
// including the private `Grade` column.
@:railsModel("households")
class Household extends rails.active_record.Base<Household> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:hasMany({foreignKey: "householdId"})
	public var children:rails.ActiveRecord.HasMany<Child>;
}
