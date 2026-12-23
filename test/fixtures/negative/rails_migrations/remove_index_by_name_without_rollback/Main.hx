import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000041",
	className: "BadNameOnlyIndexRemovalMigration",
	models: [],
	knownModels: ["models.Todo", "models.User"]
})
class BadNameOnlyIndexRemovalMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [RemoveIndexByName("todos", "index_todos_on_title")];
}

class Main {
	static function main() {}
}
