import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000015",
	className: "ExclusionFromVariable",
	externalTables: ["bookings"],
	models: []
})
class ExclusionFromVariable extends Migration {
	static var condition = "price > 0";

	public static final operations:Array<MigrationOperation> = [
		AddExclusionConstraint("bookings", "room WITH =", {name: "one_room", usingMethod: "gist", where: condition})
	];
}

class Main {
	static function main() {}
}
