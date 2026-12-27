import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000020",
	className: "BadUnsafeCheckConstraintNameMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadUnsafeCheckConstraintNameMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [AddCheckConstraint("todos", "priority >= 0", {name: "../bad_check"})];
}

class Main {
	static function main() {}
}
