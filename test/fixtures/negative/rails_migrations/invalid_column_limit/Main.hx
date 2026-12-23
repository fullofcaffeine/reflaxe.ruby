import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000021",
	className: "BadColumnOptionMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadColumnOptionMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [AddColumn("todos", "short_code", StringColumn({limit: 0}))];
}

class Main {
	static function main() {}
}
