import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Rails cannot infer a rollback for t.change; RailsHx requires an
// explicit Reversible(up, down) pair around typed change_table changes.

@:railsMigration({
	timestamp: "20260101000024",
	className: "BadIrreversibleChangeTableMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadIrreversibleChangeTableMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [
		ChangeTable("todos", {changeColumns: [{name: "title", column: StringColumn({nullable: false})}]})
	];
}

class Main {
	static function main() {}
}
