package models;

@:railsModel("reps")
class Rep extends rails.active_record.Base<Rep> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;
	@:railsColumn
	public var name:String;
	@:hasMany({inverseOf: "rep"})
	public var invoices:rails.ActiveRecord.HasMany<Invoice>;
}
