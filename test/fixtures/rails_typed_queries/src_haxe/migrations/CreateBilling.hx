package migrations;

import rails.migration.Migration;

@:railsMigration({
	timestamp: "20260501000000",
	className: "CreateBilling",
	version: "7.1",
	models: ["models.Customer", "models.Rep", "models.Invoice"]
})
class CreateBilling extends Migration {}
