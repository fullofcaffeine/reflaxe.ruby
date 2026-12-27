import rails.migration.Migration;
import rails.migration.MigrationOperation;

// A single change_table block should not add and remove timestamps at once;
// the typed operation reports that contradictory intent at compile time.

@:railsMigration({
	timestamp: "20260101000021",
	className: "BadChangeTableTimestampConflictMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadChangeTableTimestampConflictMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [ChangeTable("todos", {timestamps: {}, removeTimestamps: {}})];
}

class Main {
	static function main() {}
}
