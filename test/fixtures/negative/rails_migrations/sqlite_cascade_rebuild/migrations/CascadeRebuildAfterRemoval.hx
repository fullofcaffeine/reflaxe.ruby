package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({timestamp: "20260101000095", className: "CascadeRebuildAfterRemoval", models: []})
class CascadeRebuildAfterRemoval extends Migration {
	public static final operations:Array<MigrationOperation> = [AddColumn("users", "email", StringColumn({}))];
}
