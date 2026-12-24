import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000047",
	className: "BadUpBranchIrreversibleMigration",
	models: [],
	knownModels: ["models.Todo", "models.User"]
})
class BadUpBranchIrreversibleMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [Reversible([Irreversible("rollback is impossible")], [])];
}

class Main {
	static function main() {}
}
