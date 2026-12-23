package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({timestamp: "20260101000083", className: "TableTypoMisspelled", models: []})
class TableTypoMisspelled extends Migration {
	public static final operations:Array<MigrationOperation> = [AddColumn("acounts", "plan", StringColumn({}))];
}
