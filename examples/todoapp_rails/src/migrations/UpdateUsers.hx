package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// User profile migration.
//
// Demonstrates: adding a required, unique column to a table that may already
// hold rows. One shared default plus a unique index fails as soon as the table
// has two rows, so the migration uses the usual four steps:
// 1. add `email` as a nullable column with no default;
// 2. `Backfill`: write one distinct placeholder address to each existing row;
// 3. set `NOT NULL`;
// 4. add the unique index.
// `role` has no uniqueness rule, so a shared default is safe for it.
// Type safety: `knownModels` checks every table name and every reference to
// an existing column (`Backfill`, `ChangeNull`, `AddIndex`) against
// `models.User`. The snapshot stays independent of the model otherwise: the model already has
// `email` and `role`, and this migration is what added them. The names that
// `AddColumn` defines are not checked.
// IntelliSense: editors should complete `AddColumn`, `ChangeNull`, `AddIndex`,
// and typed column/index option fields.
// Ruby/Rails output: a timestamped ActiveRecord migration with `add_column`,
// a batched `find_each` over a class of the migration, `change_column_null`,
// and `add_index`.
//
// No raw SQL: the text comes from Ruby, so it does not depend on the `||`
// operator, which means OR in MySQL. A rollback leaves the addresses, and then
// `AddColumn` removes the column. A real app replaces the placeholder
// addresses before it relies on them for sign-in.
//
// This migration was edited in place because the todoapp database is
// disposable and the file is a teaching artifact. In a real app, never edit a
// migration that has already run anywhere: add a new migration instead.
@:railsMigration({
	timestamp: "20260101000002",
	className: "UpdateUsers",
	version: "7.1",
	models: [],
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
