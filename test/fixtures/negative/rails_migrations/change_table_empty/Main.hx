import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Empty change_table blocks do not describe a durable schema change;
// RailsHx rejects them before generating a no-op migration block.

@:railsMigration({
	timestamp: "20260101000020",
	className: "BadEmptyChangeTableMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadEmptyChangeTableMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [ChangeTable("todos", {})];
}

class Main {
	static function main() {}
}
