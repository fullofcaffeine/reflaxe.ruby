import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({timestamp: "20260101000009", className: "BadDateDefault", models: []})
class BadDateDefault extends Migration {
	public static final operations:Array<MigrationOperation> = [AddColumn("todos", "seen", DateColumn({defaultValue: "now()"}))];
}

class Main {
	static function main() {}
}
