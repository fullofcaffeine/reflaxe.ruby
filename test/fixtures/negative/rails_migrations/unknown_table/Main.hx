import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Demonstrates fail-closed table validation: knownModels gives the compiler
// the existing typed schema, so misspelled table names are rejected before
// Rails sees the migration.

@:railsMigration({
	timestamp: "20260101000010",
	className: "BadUnknownTableMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadUnknownTableMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [AddIndex("todoss", "title", {unique: false})];
}

class Main {
	static function main() {}
}
