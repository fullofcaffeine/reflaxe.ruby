package models;

// The association targets are an extern class: Rails owns that model and its columns.
@:railsModel("notes")
class Note extends rails.active_record.Base<Note> {
	@:railsColumn public var legacyAccountId:Int;
	@:belongsTo({foreignKey: "legacyAccountId", inverseOf: "notes"})
	public var legacyAccount:rails.ActiveRecord.BelongsTo<LegacyAccount>;
	@:hasMany({foreignKey: "noteId", inverseOf: "note"})
	public var accounts:rails.ActiveRecord.HasMany<LegacyAccount>;
	@:railsColumn public var ownerAccountId:Int;
	@:belongsTo({foreignKey: "ownerAccountId", className: "LegacyAccount"})
	public var owner:rails.ActiveRecord.BelongsTo<LegacyAccount>;
}
