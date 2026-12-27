import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000042",
	className: "BadNameOnlyForeignKeyRemovalMigration",
	models: [],
	knownModels: ["models.Todo", "models.User"]
})
class BadNameOnlyForeignKeyRemovalMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [RemoveForeignKeyByName("todos", "fk_todos_users")];
}

class Main {
	static function main() {}
}
