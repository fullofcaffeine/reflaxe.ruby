package accounts;

import catalog.Item;

// Model in another package: its nested criteria for `items` are built from the
// columns of `catalog.Item`. `tier` has no declared type: its literal
// initializer makes it a `String` column in `Owner.where(...)` and `Owner.f`,
// as Haxe types the field itself.
@:railsModel("owners")
class Owner extends rails.active_record.Base<Owner> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var name:String;

	@:railsColumn
	public var tier = "basic";

	@:hasMany({inverseOf: "owner"})
	public var items:rails.ActiveRecord.HasMany<Item>;
}
