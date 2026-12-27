import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({timestamp: "20260101000009", className: "WrongDefault"})
class WrongDefault extends Migration {
	public static final operations:Array<MigrationOperation> = [
		ChangeTable("visits", {changeNulls: [{name: "day", nullable: false, defaultValue: SqlDefault(CurrentDate)}]})
	];
}

class Main {
	static function main() {}
}
