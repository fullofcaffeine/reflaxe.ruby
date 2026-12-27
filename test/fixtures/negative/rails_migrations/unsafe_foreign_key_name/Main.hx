import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000019",
	className: "BadUnsafeForeignKeyNameMigration",
	models: [],
	knownModels: ["models.Todo", "models.User"]
})
class BadUnsafeForeignKeyNameMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [AddForeignKey("todos", "users", {column: "user_id", name: "../bad_fk"})];
}

class Main {
	static function main() {}
}
