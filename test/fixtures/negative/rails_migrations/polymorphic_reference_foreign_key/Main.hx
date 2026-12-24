import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Rails raises at runtime for polymorphic references with foreign keys;
// RailsHx turns that into a compile-time migration diagnostic.

@:railsMigration({
	timestamp: "20260101000019",
	className: "BadPolymorphicReferenceForeignKeyMigration",
	models: [],
	knownModels: ["models.Todo"]
})
class BadPolymorphicReferenceForeignKeyMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [AddReference("todos", "taggable", {polymorphic: true, foreignKey: true})];
}

class Main {
	static function main() {}
}
