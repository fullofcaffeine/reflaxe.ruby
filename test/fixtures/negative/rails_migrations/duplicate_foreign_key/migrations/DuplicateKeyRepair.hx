package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({timestamp: "20260101000063", className: "DuplicateKeyRepair", models: []})
class DuplicateKeyRepair extends Migration {
	public static final operations:Array<MigrationOperation> = [
		Reversible([
			RemoveForeignKeyByNameIfExists("todos", "fk_todos_users"),
			RemoveForeignKeyIfExists("todos", "users"),
			AddForeignKey("todos", "users", {
				column: "user_id",
				name: "fk_todos_users"
			})
		], [])
	];
}
