package models;

/**
	An invoice has the association types of a normal list page: a required
	customer, an optional sales person, and nullable columns. `lockVersion` turns
	on the optimistic locking of Rails.
**/
@:railsModel("invoices")
@:railsTimestamps
class Invoice extends rails.active_record.Base<Invoice> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;
	@:railsColumn
	public var number:String;
	@:railsColumn({defaultValue: "draft"})
	@:railsEnum({validate: true})
	public var status:InvoiceStatus;
	@:railsColumn({defaultValue: false})
	public var disputed:Bool;
	@:railsColumn
	public var issuedOn:ruby.Date;
	@:railsColumn({dbType: "datetime"})
	public var paidAt:Null<ruby.Time>;
	@:railsColumn
	public var totalCents:Int;
	@:railsColumn
	public var taxRate:Float;
	@:railsColumn
	public var region:Null<String>;
	@:railsColumn
	public var customerId:Int;
	@:railsColumn
	public var repId:Null<Int>;
	@:railsColumn({defaultValue: 0})
	public var lockVersion:Int;
	@:belongsTo({inverseOf: "invoices"})
	public var customer:rails.ActiveRecord.BelongsTo<Customer>;
	@:belongsTo({optional: true, inverseOf: "invoices"})
	public var rep:rails.ActiveRecord.BelongsTo<Rep>;

	/** Not paid yet. **/
	@:railsScope
	public static function open() {
		return Invoice.whereNot({status: Paid});
	}
}
