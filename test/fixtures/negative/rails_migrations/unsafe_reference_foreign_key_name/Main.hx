import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000022",
	className: "BadUnsafeReferenceForeignKeyNameMigration",
	models: []
})
class BadUnsafeReferenceForeignKeyNameMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [
		CreateTable("chat_messages", {
			columns: [Reference("user", {foreignKeyName: "../bad_reference_fk"})]
		})
	];
}

class Main {
	static function main() {}
}
