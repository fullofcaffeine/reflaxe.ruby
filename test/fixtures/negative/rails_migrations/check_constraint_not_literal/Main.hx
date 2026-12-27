import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000015",
	className: "CheckFromVariable",
	externalTables: ["bookings"],
	models: []
})
class CheckFromVariable extends Migration {
	static var condition = "price > 0";

	public static final operations:Array<MigrationOperation> = [AddCheckConstraint("bookings", condition, {name: "price_positive"})];
}

class Main {
	static function main() {}
}
