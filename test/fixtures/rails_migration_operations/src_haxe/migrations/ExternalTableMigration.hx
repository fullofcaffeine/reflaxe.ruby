package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Demonstrates the Rails-owned table escape path: externalTables keeps
// known typed models checked while allowing deliberate integration with
// pre-existing/engine-owned Rails schema that Haxe does not own.
@:railsMigration({
	timestamp: "20260101000012",
	className: "ExternalTableMigration",
	models: [],
	knownModels: ["models.Todo"],
	externalTables: ["legacy_events"]
})
class ExternalTableMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [AddIndex("legacy_events", "external_id", {unique: true})];
}
