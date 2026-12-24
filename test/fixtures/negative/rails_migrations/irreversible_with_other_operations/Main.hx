import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000048",
	className: "BadMixedDownBranchIrreversibleMigration",
	models: [],
	knownModels: ["models.Todo", "models.User"]
})
class BadMixedDownBranchIrreversibleMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [
		Reversible([], [
			Irreversible("rollback is impossible"),
			AddColumn("widgets", "status", StringColumn({}))
		])
	];
}

class Main {
	static function main() {}
}
