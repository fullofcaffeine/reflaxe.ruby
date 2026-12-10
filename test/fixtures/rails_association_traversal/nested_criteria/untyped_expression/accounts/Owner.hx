package accounts;

import catalog.Item;

// Warning RHX2016: `tier` has no declared type, and its initializer is not a
// literal, so RailsHx cannot give its criteria and field ref a type.
@:railsModel("owners")
class Owner extends rails.active_record.Base<Owner> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn
	public var name:String;

	@:railsColumn
	public var tier = "ba" + "sic";

	@:hasMany({inverseOf: "owner"})
	public var items:rails.ActiveRecord.HasMany<Item>;
}
