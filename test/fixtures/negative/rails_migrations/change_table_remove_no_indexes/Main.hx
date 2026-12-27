import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Reversible change_table index removal keeps the indexed columns as
// typed metadata; empty groups cannot describe a real Rails index.

@:railsMigration({
	timestamp: "20260101000023",
	className: "BadEmptyChangeTableRemoveIndexesMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadEmptyChangeTableRemoveIndexesMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [ChangeTable("todos", {removeIndexes: []})];
}

class Main {
	static function main() {}
}
