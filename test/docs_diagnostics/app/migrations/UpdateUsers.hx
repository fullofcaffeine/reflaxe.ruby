package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({timestamp: "20260101000001", className: "UpdateUsers"})
class UpdateUsers extends Migration {
	public static final operations:Array<MigrationOperation> = [
		ChangeNull("users", "email", false),
		ChangeDefault("todos", "due_on", NullDefault, StringDefault("2026-01-01")),
		ChangeDefault("todos", "data", NullDefault, JsonDefault("{}"))
	];
}
