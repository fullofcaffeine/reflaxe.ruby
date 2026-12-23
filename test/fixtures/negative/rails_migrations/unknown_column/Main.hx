import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Demonstrates fail-closed column validation: typed model metadata lets
// RailsHx reject invalid index references while preserving Rails-shaped
// string/symbol output in the generated migration.

@:railsMigration({
	timestamp: "20260101000011",
	className: "BadUnknownColumnMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadUnknownColumnMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [AddIndex("todos", "missing_title", {unique: false})];
}

class Main {
	static function main() {}
}
