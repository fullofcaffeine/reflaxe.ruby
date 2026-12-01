package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

// Hostile literals in a migration.
//
// A column default and raw SQL are data for the database. Ruby must not
// interpolate them when the migration runs, and a multi-line SQL string must
// stay one Ruby string literal. The smoke test runs this migration against a
// recording stub and compares the recorded values with the text below.
@:railsMigration({
	timestamp: "20260201000000",
	className: "CreateHostileNotes",
	version: "7.1",
	models: []
})
class CreateHostileNotes extends Migration {
	public static final operations:Array<MigrationOperation> = [
		CreateTable("hostile_notes",
			{
				columns: [
					Column("body", StringColumn({nullable: false, defaultValue: "price #{6 * 7} #@secret #$0 `echo PWNED`"}))
				],
				timestamps: false
			}),
		ExecuteSql("UPDATE hostile_notes\nSET body = '#{6 * 7}'\tWHERE body = '%>'", "UPDATE hostile_notes SET body = '#@secret'"),
		DataMigration("UPDATE hostile_notes SET body = '#$0'", "UPDATE hostile_notes SET body = '#{`echo PWNED`}'")
	];
}
