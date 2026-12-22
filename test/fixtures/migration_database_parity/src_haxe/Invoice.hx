/** A model whose columns become the table of a scenario. **/
@:railsModel("invoices")
@:railsTimestamps
class Invoice extends rails.active_record.Base<Invoice> {
	@:railsColumn({nullable: false, defaultValue: "it's new", index: true}) public var state:String;
	@:railsColumn({
		dbType: "decimal",
		precision: 12,
		scale: 4,
		defaultValue: 10.25
	}) public var amount:Float;
	@:railsColumn({dbType: "bigint", unique: true, index: true}) public var number:Null<Int>;
	@:railsColumn({dbType: "date", defaultValue: "2026-01-31"}) public var dueOn:Null<String>;
}
