import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000015",
	className: "BadUnsafeSqlMigration",
	models: []
})
class BadUnsafeSqlMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [ExecuteSql("UPDATE todos SET title = 'x'", "")];
}

class Main {
	static function main() {}
}
