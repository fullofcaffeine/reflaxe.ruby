package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// `slug` gets a different text in each row, and `body` a copy of the heading.
// The text has the characters that Ruby and SQL treat as special.
@:railsMigration({
	timestamp: "20260401000004",
	className: "AddBodyToNotes",
	version: "7.1",
	knownModels: ["models.Note"]
})
class AddBodyToNotes extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddColumn("notes", "body", TextColumn({})),
		AddColumn("notes", "slug", StringColumn({})),
		Backfill("notes", "body", [ColumnPart("heading")], {}),
		Backfill("notes", "slug", [ColumnPart("heading"), TextPart("-'#{id}'-"), ColumnPart("id")], {
			batchSize: 2
		}),
		ChangeNull("notes", "body", false),
		ChangeNull("notes", "slug", false),
		AddIndex("notes", "slug", {unique: true})
	];
}
