package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({timestamp: "20260101000062", className: "DuplicateKeyAddSecond", models: []})
class DuplicateKeyAddSecond extends Migration {
	public static final operations:Array<MigrationOperation> = [
		AddForeignKey("todos", "users", {column: "user_id", name: "fk_todos_users", ifNotExists: true})
	];
}
