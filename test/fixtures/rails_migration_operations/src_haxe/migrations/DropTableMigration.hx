package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Demonstrates reversible destructive migration validation: DropTableIfExists is
// allowed only inside Reversible, and knownModels makes the table reference
// compile-time checked without emitting another create_table.
@:railsMigration({
	timestamp: "20260101000013",
	className: "DropTableMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class DropTableMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [Reversible([DropTableIfExists("todos")], [])];
}
