package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({
	timestamp: "20260101000093",
	className: "CascadeRebuildWithoutTransaction",
	models: [],
	disableDdlTransaction: true
})
class CascadeRebuildWithoutTransaction extends Migration {
	public static final operations:Array<MigrationOperation> = [ChangeNull("users", "name", false)];
}
