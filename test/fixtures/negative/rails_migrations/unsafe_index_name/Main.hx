import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000018",
	className: "BadUnsafeIndexNameMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadUnsafeIndexNameMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [AddIndex("todos", "title", {name: "../bad_index"})];
}

class Main {
	static function main() {}
}
