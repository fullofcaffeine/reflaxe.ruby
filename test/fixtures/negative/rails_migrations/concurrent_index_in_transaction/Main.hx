import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Concurrent indexes require Rails to run this migration outside its
// default DDL transaction; the compiler rejects the operation otherwise.

@:railsMigration({
	timestamp: "20260101000024",
	className: "BadConcurrentIndexWithoutDisabledDdlMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadConcurrentIndexWithoutDisabledDdlMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [
		AddIndex("todos", "title", {name: "index_todos_on_title_concurrently", indexAlgorithm: Concurrently})
	];
}

class Main {
	static function main() {}
}
