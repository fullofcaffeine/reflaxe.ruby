import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({timestamp: "20260101000009", className: "WrongDefault"})
class WrongDefault extends Migration {
	public static final operations:Array<MigrationOperation> = [
		CreateTable("visits", {
			columns: [
				Column("day", DateColumn({})),
				Column("rank", IntegerColumn({})),
				Column("data", JsonColumn({}))
			]
		}),
		ChangeDefault("visits", "rank", NullDefault, SqlDefault(CurrentTimestamp))
	];
}

class Main {
	static function main() {}
}
