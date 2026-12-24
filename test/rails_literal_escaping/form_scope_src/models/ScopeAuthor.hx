package models;

// Fixture model: a second model. Its field and attachment refs must not enter
// a form that is scoped to `ScopeNote`.
@:railsModel("scope_authors")
class ScopeAuthor extends rails.active_record.Base<ScopeAuthor> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var email:String;

	@:belongsTo({optional: true})
	public var editor:rails.ActiveRecord.BelongsTo<ScopeAuthor>;

	@:railsColumn
	public var editorId:Null<Int>;

	@:hasOneAttached
	public var avatar:rails.active_storage.One<ScopeAuthor>;
}
