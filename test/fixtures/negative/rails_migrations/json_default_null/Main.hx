import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({timestamp: "20260101000009", className: "WrongDefault"})
class WrongDefault extends Migration {
	public static final operations:Array<MigrationOperation> = [ChangeDefault("visits", "data", NullDefault, JsonDefault("null"))];
}

class Main {
	static function main() {}
}
