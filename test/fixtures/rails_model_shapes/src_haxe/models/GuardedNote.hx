package models;

// A class macro that RailsHx has no option for, next to an association with an extern target.
@:railsModel("guarded_notes")
@:railsClassMacro("query_constraints", ["tenant_id", "id"])
class GuardedNote extends rails.active_record.Base<GuardedNote> {
	@:railsColumn public var legacyAccountId:Int;
	@:belongsTo({foreignKey: "legacyAccountId"})
	public var legacyAccount:rails.ActiveRecord.BelongsTo<LegacyAccount>;
}
