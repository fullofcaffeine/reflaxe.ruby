package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// `CreateTodos` and `UpdateTodos` each made a foreign key on `todos.user_id`.
// This removes both and adds one. PostgreSQL and MySQL remove one key for each
// call. SQLite removes both with the first call, so the second one needs
// `IfExists`. A rollback keeps the one key.
@:railsMigration({
	timestamp: "20260101000005",
	knownModels: ["models.Todo", "models.User"]
})
class DeduplicateTodosUserForeignKey extends Migration {
	public static final operations:Array<MigrationOperation> = [
		Reversible([
			RemoveForeignKeyByNameIfExists("todos", "fk_todos_users"),
			RemoveForeignKeyIfExists("todos", "users"),
			AddForeignKey("todos", "users", {
				column: "user_id",
				name: "fk_todos_users",
				deferrable: Deferred
			})
		], [])
	];
}
