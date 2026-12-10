package models.billing;

// `Billing::Invoice` in `app/models/billing/invoice.rb`, table `billing_invoices`.
//
// The app has no `app/models/billing.rb`: `Billing` is an implicit namespace
// that Zeitwerk defines from the directory, so the compact
// `class Billing::Invoice < ApplicationRecord` form loads. The table is the
// one that `rails generate model billing/invoice` makes through
// `Billing.table_name_prefix`; RailsHx writes it out
// (`self.table_name = "billing_invoices"`), so no `billing.rb` is needed.
// `AppRoutes` still routes the model as `resources :invoices` inside
// `namespace :billing`: the route name comes from the model's route key, not
// from the table.
@:railsModel("billing_invoices")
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
