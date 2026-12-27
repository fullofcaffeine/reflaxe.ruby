import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Reversible change_table column removal must name the historical
// columns being removed; an empty group is rejected before Ruby is emitted.

@:railsMigration({
	timestamp: "20260101000022",
	className: "BadEmptyChangeTableRemoveColumnsMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadEmptyChangeTableRemoveColumnsMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [ChangeTable("todos", {removeColumns: [{columns: [], column: StringColumn({})}]})];
}

class Main {
	static function main() {}
}
