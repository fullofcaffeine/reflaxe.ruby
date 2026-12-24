package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({timestamp: "20260101000003", className: "UpdateTags"})
class UpdateTags extends Migration {
	public static final operations:Array<MigrationOperation> = [
		Reversible([RemoveColumnIfExists("tags", "label")], []),
		AddReference("tags", "user", {foreignKey: true})
	];
}
