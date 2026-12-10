package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// The `billing_invoices` table of `Billing::Invoice`, as an immutable operation snapshot.
@:railsMigration({
	timestamp: "20260201000000",
	className: "CreateInvoices",
	version: "7.1",
	models: [],
	knownModels: ["models.billing.Invoice"]
})
class CreateInvoices extends Migration {
	public static final operations:Array<MigrationOperation> = [
		CreateTable("billing_invoices", {
			columns: [
				Column("number", StringColumn({nullable: false})),
				Index(["number"], {}),
				Column("settled", BooleanColumn({nullable: false, defaultValue: false}))
			],
			timestamps: true
		})
	];
}
