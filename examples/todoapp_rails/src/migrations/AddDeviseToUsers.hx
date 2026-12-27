package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000004",
	knownModels: ["models.User"]
})
class AddDeviseToUsers extends Migration {
	public static final operations:Array<MigrationOperation> = [
		AddColumn("users", "encrypted_password", StringColumn({nullable: false, defaultValue: ""}))
	];
}
