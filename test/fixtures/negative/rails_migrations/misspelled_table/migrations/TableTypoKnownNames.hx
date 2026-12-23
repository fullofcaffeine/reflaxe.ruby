package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({
	timestamp: "20260101000082",
	className: "TableTypoKnownNames",
	models: [],
	externalTables: ["legacy_event"]
})
class TableTypoKnownNames extends Migration {
	public static final operations:Array<MigrationOperation> = [
		AddColumn("accounts", "plan", StringColumn({})),
		AddColumn("audit_logs", "level", StringColumn({})),
		AddColumn("legacy_event", "kind", StringColumn({})),
		AddColumn("solid_queue_jobs", "note", StringColumn({}))
	];
}
