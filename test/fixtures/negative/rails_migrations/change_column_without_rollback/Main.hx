import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000009",
	className: "BadIrreversibleOperationMigration",
	models: []
})
class BadIrreversibleOperationMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [ChangeColumn("todos", "title", StringColumn({nullable: false}))];
}

class Main {
	static function main() {}
}
