import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000043",
	className: "BadMixedChangeTableValidationMigration",
	models: [],
	knownModels: ["models.Todo", "models.User"]
})
class BadMixedChangeTableValidationMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [
		ChangeTable("todos", {columns: [Column("audit_flag", BooleanColumn({}))], validateConstraints: ["todos_constraint"]})
	];
}

class Main {
	static function main() {}
}
