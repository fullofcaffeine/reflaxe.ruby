import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000046",
	className: "BadTopLevelIrreversibleMigration",
	models: [],
	knownModels: ["models.Todo", "models.User"]
})
class BadTopLevelIrreversibleMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [Irreversible("rollback is impossible")];
}

class Main {
	static function main() {}
}
