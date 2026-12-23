package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Demonstrates the historical-snapshot rule: knownModels validates that
// table/column references are real in today's typed model contract, but it
// does not mean every current model field already existed when this old
// migration ran. AddColumn("todos", "title", ...) stays valid even
// though models.Todo now declares title.
@:railsMigration({
	timestamp: "20260101000016",
	className: "HistoricalAddColumnMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class HistoricalAddColumnMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [AddColumn("todos", "title", StringColumn({nullable: false}))];
}
