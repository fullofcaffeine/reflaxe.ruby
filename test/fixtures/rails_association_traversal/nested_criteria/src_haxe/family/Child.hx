package family;

// A column type that only this module can name. Haxe gives a private type no
// path outside its module, so the nested criteria of `family.Parent` and
// `family.Household`, built in their own modules, cannot write `Grade`.
// RailsHx refers to it by module and name instead, and the criteria keep the
// type: `Grade.Top` type-checks and the String "top" does not.
// Earlier releases failed to compile both models: "Type not found : Grade".
private enum abstract Grade(String) {
	var Top = "top";
	var Low = "low";
}

// `Parent` and `Child` name each other, so `Parent` reads these columns from
// this file while `Child` is still being built. `Household` names `Child`
// only, and reads the columns of the built class (see Main.hx).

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

	// Only this module can write `Grade.Top`; other modules pass a value read
	// from a record, such as `child.grade`.
	// Ruby output: `Parent.joins(:children).where(children: {grade: "top"}).count()`.
	public static function topParentCount():Int {
		return Parent.joins(Parent.a.children).where({children: {grade: Grade.Top}}).count();
	}

	public static function topHouseholdCount():Int {
		return Household.joins(Household.a.children).where({children: {grade: Grade.Top}}).count();
	}
}
