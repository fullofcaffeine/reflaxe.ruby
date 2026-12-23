package accounts;

import catalog.Item;

// RHX2016 at `tier`: it has no declared type and no literal value.
@:railsModel("owners")
class Owner extends rails.active_record.Base<Owner> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var tier = "ba" + "sic";

	@:hasMany({inverseOf: "owner"})
	public var items:rails.ActiveRecord.HasMany<Item>;
}
