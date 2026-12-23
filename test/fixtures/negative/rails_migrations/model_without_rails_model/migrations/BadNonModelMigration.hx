package migrations;

import rails.migration.Migration;

@:railsMigration({
	timestamp: "20260101000003",
	className: "BadNonModelMigration",
	models: ["invalid.Plain"]
})
class BadNonModelMigration extends Migration {}
