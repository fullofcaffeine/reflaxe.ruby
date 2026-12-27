package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({
	timestamp: "20260101000000",
	knownModels: ["models.User", "models.Todo"]
})
class CreateTodos extends Migration {
	public static final operations:Array<MigrationOperation> = [
		CreateTable("users", {
			columns: [
				Column("name", StringColumn({nullable: false})),
				Index(["name"], {})
			],
			timestamps: true
		}),
		CreateTable("todos", {
			columns: [
				Column("title", StringColumn({nullable: false})),
				Index(["title"], {}),
				Column("notes", TextColumn({nullable: false, defaultValue: ""})),
				Column("is_completed", BooleanColumn({nullable: false, defaultValue: false})),
				Reference("user", {nullable: false, foreignKey: true})
			],
			timestamps: true
		})
	];
}
