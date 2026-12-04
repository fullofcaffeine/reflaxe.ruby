package models;

// Fixture model: the model that scopes the forms in the form-scope fixtures.
// `@:hasOneAttached` gives it an attachment ref, which `<file_field>` accepts
// like a column field ref.
@:railsModel("scope_notes")
class ScopeNote extends rails.active_record.Base<ScopeNote> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var title:String;

	@:railsColumn
	public var body:String;

	@:railsColumn
	public var pinned:Bool;

	@:hasOneAttached
	public var cover:rails.active_storage.One<ScopeNote>;
}
