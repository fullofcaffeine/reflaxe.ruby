package models.billing;

// `Billing::Invoice` in `app/models/billing/invoice.rb`, table `invoices`.
//
// The app has no `app/models/billing.rb`: `Billing` is an implicit namespace
// that Zeitwerk defines from the directory, so the compact
// `class Billing::Invoice < ApplicationRecord` form loads. The table name is
// written out (`self.table_name = "invoices"`), which is also what Rails
// derives when the namespace has no `table_name_prefix`.
@:railsModel("invoices")
@:railsTimestamps
class Invoice extends rails.active_record.Base<Invoice> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({index: true})
	public var number:String;

	@:railsColumn({defaultValue: false})
	public var settled:Bool;

	@:validates({presence: true})
	public var numberValidation:rails.ActiveRecord.Validation<String>;
}
