package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// An old migration. `Note` has no `title` today, but `CreateNotes` made the column.
@:railsMigration({
	timestamp: "20260401000002",
	className: "IndexNoteTitles",
	version: "7.1",
	knownModels: ["models.Note"]
})
class IndexNoteTitles extends Migration {
	static final operations:Array<MigrationOperation> = [AddIndex("notes", "title", {}), AddIndex("notes", "created_at", {})];
}
