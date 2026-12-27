package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// The column definition of a model cannot have an SQL default, so the
// migration that creates the table adds it.
@:railsMigration({timestamp: "20260101000009", className: "CreateVisits", models: ["models.Visit"]})
class CreateVisits extends Migration {
	static final operations:Array<MigrationOperation> = [ChangeDefault("visits", "seen_on", NullDefault, SqlDefault(CurrentDate))];
}
