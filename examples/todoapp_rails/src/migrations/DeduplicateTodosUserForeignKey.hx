package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Corrective migration: one foreign key from `todos.user_id` to `users`.
//
// The mistake: `CreateTodos` adds a foreign key with `Reference("user",
// {foreignKey: true})`, and `UpdateTodos` adds a second one on the same
// column with `AddForeignKey`. `ifNotExists: true` did not prevent it: Rails
// compares the name, and the first key has a generated name. The database
// then held two constraints, and `db/schema.rb` listed
// `add_foreign_key "todos", "users"` twice.
//
// Demonstrates: the repair for a migration that has already run. Earlier
// todoapp migrations were edited in place; this one is a new migration,
// because an edit does not run again on a database that already has both
// keys. The `up` list removes the key of each earlier migration and adds one
// key back.
// Type safety: `knownModels` checks the table names against `models.Todo`
// and `models.User`. The compiler replays the foreign keys of all migrations
// in timestamp order and warns when a column still has two after the last
// one (`-D reflaxe_ruby_strict_duplicate_foreign_keys` makes that an error).
// Without this migration, the todoapp compile prints that warning at the
// `AddForeignKey` of `UpdateTodos`.
// IntelliSense: editors should complete `RemoveForeignKeyByNameIfExists`,
// `RemoveForeignKeyIfExists`, and the `AddForeignKey` option fields.
// Ruby/Rails output: a `reversible` block with two `remove_foreign_key` lines
// and one `add_foreign_key` line.
//
// Both removals are needed. PostgreSQL and MySQL remove one constraint for
// each call: the named key of `UpdateTodos` first, then the generated-name key
// of `CreateTodos`. SQLite does not keep constraint names, so the first call
// already removes every foreign key of `todos`, and `IfExists` lets the second
// call pass.
//
// The down list is empty on purpose. One foreign key is a valid state for
// every earlier migration, and rollback must not bring the duplicate back.
//
// The key has no `onDelete: Cascade`, for the reason that `UpdateTodos`
// explains.
@:railsMigration({
	timestamp: "20260101000005",
	className: "DeduplicateTodosUserForeignKey",
	version: "7.1",
	models: [],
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
