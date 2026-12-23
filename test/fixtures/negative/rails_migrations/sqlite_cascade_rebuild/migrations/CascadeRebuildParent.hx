package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({timestamp: "20260101000092", className: "CascadeRebuildParent", models: []})
class CascadeRebuildParent extends Migration {
	public static final operations:Array<MigrationOperation> = [ChangeNull("users", "name", false), ChangeNull("projects", "name", false)];
}
