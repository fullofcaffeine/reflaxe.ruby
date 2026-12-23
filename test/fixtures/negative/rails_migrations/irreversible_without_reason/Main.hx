import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000049",
	className: "BadEmptyIrreversibleReasonMigration",
	models: [],
	knownModels: ["models.Todo", "models.User"]
})
class BadEmptyIrreversibleReasonMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [Reversible([], [Irreversible("")])];
}

class Main {
	static function main() {}
}
