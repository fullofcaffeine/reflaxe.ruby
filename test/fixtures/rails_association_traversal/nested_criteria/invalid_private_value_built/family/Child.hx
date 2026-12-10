package family;

// Invalid: `grade` is the private `Grade` of this module, and the String
// "top" is not one. `Household` reads the columns of the built `Child` class.
// A fallback to the underlying `String` would accept this query.
private enum abstract Grade(String) {
	var Top = "top";
	var Low = "low";
}

@:railsModel("children")
class Child extends rails.active_record.Base<Child> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var grade:Grade;

	@:railsColumn({index: true})
	public var parentId:Int;

	@:railsColumn({index: true})
	public var householdId:Int;

	@:belongsTo({foreignKey: "parentId", inverseOf: "children"})
	public var parent:rails.ActiveRecord.BelongsTo<Parent>;

	public static function topParentCount():Int {
		return Parent.where({children: {grade: Grade.Top}}).count();
	}

	public static function topHouseholdCount():Int {
		return Household.where({children: {grade: "top"}}).count();
	}
}
