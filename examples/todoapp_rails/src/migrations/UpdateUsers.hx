package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// `email` is required and unique, and the table can already have rows. So the
// steps are: add the column, give each row its own address, then require it.
//
// Try it: write `AddIndex("userz", ...)`. Haxe stops with "AddIndex table
// references unknown table "userz"". In Rails, `db:migrate` fails.
@:railsMigration({
	timestamp: "20260101000002",
	knownModels: ["models.User"]
})
class UpdateUsers extends Migration {
	public static final operations:Array<MigrationOperation> = [
		AddColumn("users", "email", StringColumn({nullable: true})),
		Backfill("users", "email", [TextPart("user-"), ColumnPart("id"), TextPart("@example.invalid")], {}),
		ChangeNull("users", "email", false),
		AddIndex("users", "email", {unique: true}),
		AddColumn("users", "role", StringColumn({nullable: false, defaultValue: "member"})),
		AddIndex("users", "role", {ifNotExists: true})
	];
}
