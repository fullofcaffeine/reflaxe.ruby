package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({timestamp: "20260101000081", className: "TableTypoCreateLogs", models: []})
class TableTypoCreateLogs extends Migration {
	public static final operations:Array<MigrationOperation> = [CreateTable("audit_logs", {columns: [Column("note", StringColumn({}))]})];
}
