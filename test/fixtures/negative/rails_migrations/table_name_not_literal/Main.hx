import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000005",
	className: "BadOperationMigration",
	models: []
})
class BadOperationMigration extends Migration {
	static final tableName = "todos";
	public static final operations:Array<MigrationOperation> = [AddColumn(tableName, "priority", IntegerColumn({nullable: false}))];
}

class Main {
	static function main() {}
}
