package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({timestamp: "20260101000094", className: "CascadeRemoveKeys", models: []})
class CascadeRemoveKeys extends Migration {
	public static final operations:Array<MigrationOperation> = [
		Reversible([
			RemoveForeignKeyIfExists("todos", "users"),
			RemoveForeignKeyIfExists("comments", "users")
		], [])
	];
}
