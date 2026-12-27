package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260401000003",
	className: "RenameNoteTitle",
	version: "7.1",
	knownModels: ["models.Note"]
})
class RenameNoteTitle extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([RenameColumn("notes", "title", "heading")], [RenameColumn("notes", "heading", "title")])
	];
}
