package catalog;

import accounts.Owner;

// Warning RHX2016: `mood` has a type that only `catalog/import.hx` names. The
// file itself does not show where `Mood` comes from, so `accounts.Owner`
// cannot resolve it from this source, and the nested criteria column stays
// unchecked. -D reflaxe_ruby_strict_model_column_types makes it an error.
@:railsModel("items")
class Item extends rails.active_record.Base<Item> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var kind:ItemKind;

	@:railsColumn({nullable: true, dbType: "json"})
	public var label:Null<{text:String, ?kind:ItemKind}>;

	@:railsColumn({nullable: true})
	public var mood:Null<Mood>;

	@:railsColumn({index: true})
	public var ownerId:Int;

	@:belongsTo({foreignKey: "ownerId", inverseOf: "items"})
	public var owner:rails.ActiveRecord.BelongsTo<Owner>;
}
