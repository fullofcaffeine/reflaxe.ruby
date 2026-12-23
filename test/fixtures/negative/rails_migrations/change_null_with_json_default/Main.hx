import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({timestamp: "20260101000009", className: "WrongDefault"})
class WrongDefault extends Migration {
	public static final operations:Array<MigrationOperation> = [ChangeNullWithDefault("visits", "data", false, JsonDefault("{}"))];
}

class Main {
	static function main() {}
}
