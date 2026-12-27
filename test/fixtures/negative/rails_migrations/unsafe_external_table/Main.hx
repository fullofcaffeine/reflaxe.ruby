import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000013",
	className: "UnsafeExternalTableMigration",
	models: [],
	knownModels: ["models.Todo"],
	externalTables: ["../legacy/events"]
})
class UnsafeExternalTableMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [AddIndex("legacy_events", "external_id", {unique: true})];
}

class Main {
	static function main() {}
}
