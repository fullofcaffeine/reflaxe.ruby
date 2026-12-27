import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Demonstrates the typed reference-index guardrail: Rails can disable a
// reference index or configure it, but doing both is contradictory.

@:railsMigration({
	timestamp: "20260101000018",
	className: "BadReferenceIndexConflictMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadReferenceIndexConflictMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [
		AddReference("todos", "user", {index: false, indexName: "index_todos_on_user_ref"})
	];
}

class Main {
	static function main() {}
}
