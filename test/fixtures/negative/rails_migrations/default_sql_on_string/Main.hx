import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({timestamp: "20260101000009", className: "WrongDefault"})
class WrongDefault extends Migration {
	public static final operations:Array<MigrationOperation> = [AddColumn("visits", "label", StringColumn({defaultSql: CurrentTimestamp}))];
}

class Main {
	static function main() {}
}
