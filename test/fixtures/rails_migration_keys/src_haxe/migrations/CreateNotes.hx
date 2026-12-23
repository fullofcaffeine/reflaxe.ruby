package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260401000001",
	className: "CreateNotes",
	version: "7.1",
	knownModels: ["models.Note"]
})
class CreateNotes extends Migration {
	static final operations:Array<MigrationOperation> = [
		CreateTable("notes", {columns: [Column("title", StringColumn({nullable: false}))], timestamps: true})
	];
}
