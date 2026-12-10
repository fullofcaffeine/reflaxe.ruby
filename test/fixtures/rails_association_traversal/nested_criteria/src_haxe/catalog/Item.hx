package catalog;

import accounts.Owner;

// Model whose columns `accounts.Owner` reads from this file while this class
// is still being built (see Main.hx). `kind` is an enum abstract of this
// package and `label` a structure-typed JSON column; both keep their types in
// `Owner.where({items: {...}})`.
@:railsModel("items")
class Item extends rails.active_record.Base<Item> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var kind:ItemKind;

	@:railsColumn({nullable: true, dbType: "json"})
	public var label:Null<{text:String, ?kind:ItemKind}>;

	@:railsColumn({index: true})
	public var ownerId:Int;

	@:belongsTo({foreignKey: "ownerId", inverseOf: "items"})
	public var owner:rails.ActiveRecord.BelongsTo<Owner>;
}
