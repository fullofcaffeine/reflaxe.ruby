package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({timestamp: "20260101000000", className: "CreateTodos"})
class CreateTodos extends Migration {
	public static final operations:Array<MigrationOperation> = [
		CreateTable("users", {
			columns: [
				Column("name", StringColumn({nullable: false})),
				Column("email", StringColumn({}))
			]
		}),
		CreateTable("todos", {
			columns: [
				Column("title", StringColumn({nullable: false})),
				Column("completed", BooleanColumn({defaultValue: false})),
				Column("userId", IntegerColumn({nullable: false})),
				Column("dueOn", DateColumn({})),
				Column("data", JsonColumn({}))
			]
		}),
		AddForeignKey("todos", "users", {column: "user_id"})
	];
}
