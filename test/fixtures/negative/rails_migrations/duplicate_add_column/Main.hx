import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Demonstrates same-snapshot duplicate detection. The first AddColumn is a
// valid historical operation; the second is rejected because this migration
// snapshot would emit the same column twice.

@:railsMigration({
	timestamp: "20260101000017",
	className: "BadDuplicateAddColumnMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadDuplicateAddColumnMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [
		AddColumn("todos", "title", StringColumn({nullable: false})),
		AddColumn("todos", "title", StringColumn({nullable: false}))
	];
}

class Main {
	static function main() {}
}
