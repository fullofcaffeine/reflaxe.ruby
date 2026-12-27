package models;

@:railsModel("customers")
class Customer extends rails.active_record.Base<Customer> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;
	@:railsColumn
	public var name:String;
	@:railsColumn({defaultValue: false})
	public var archived:Bool;
	@:hasMany({inverseOf: "customer"})
	public var invoices:rails.ActiveRecord.HasMany<Invoice>;
}
