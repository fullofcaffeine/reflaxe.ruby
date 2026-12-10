package models.billing;

// Negative fixture for scripts/ci/rails-owned-model-smoke.js. The smoke adds
// this module to the base fixture by its type path, and it must not compile.
// Expected: a validation needs an emitted model. The diagnostic names the file
// that Rails loads `Billing::Invoice` from, `app/models/billing/invoice.rb`:
// the packages below `models` are the Rails namespace. The table name is the
// one that `rails generate model billing/invoice` gives (`billing_invoices`).
@:railsModel("billing_invoices")
extern class Invoice extends rails.active_record.Base<Invoice> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({nullable: false})
	public var number:String;

	@:validates("number", {presence: true})
	public var numberValidation:rails.ActiveRecord.Validation<String>;
}
