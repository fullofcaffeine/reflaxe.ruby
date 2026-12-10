package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Typed follow-up migration for `todos`.
//
// Demonstrates: explicit reversible operations, a column change, a named
// deferrable foreign key, an idempotent column addition, a named check
// constraint, named indexes, a composite index, and a reversible index rename,
// all authored as Haxe enum values.
// Type safety: `MigrationOperation` constructors constrain operation shapes and
// option objects; `knownModels` lets the compiler validate table and column
// references against `models.Todo` and `models.User`; operations Rails cannot
// reverse by itself require an explicit `Reversible(up, down)` shape.
// IntelliSense: editors should complete operations such as `ChangeColumn`,
// `AddForeignKey`, `IntegerColumn`, and enum options such as `Deferred`.
// Ruby/Rails output: standard ActiveRecord migration statements.
//
// The foreign key has no `onDelete: Cascade` on purpose. SQLite changes a
// column by rebuilding the table: Rails copies the rows, drops the old table,
// and renames the copy, inside the migration transaction. Dropping `users`
// that way fires `ON DELETE CASCADE` and deletes every todo. `UpdateUsers`
// rebuilds `users` (`change_column_null`), and so does any later
// `remove_column` on it, including the rollback of an `AddColumn`. With
// `onDelete: Cascade` here, the compiler prints warning RHX2014 at each of
// those operations. `User` already declares `dependent: "destroy"`, so the
// app removes a user's todos without a database cascade.
//
// `priority` is added as `NOT NULL DEFAULT 0`. The database fills existing rows
// with the default, so this migration needs no data backfill and no raw SQL.
// `models.Todo.priority` is the matching typed column.
//
// Known mistake, kept as history: `CreateTodos` already adds a foreign key on
// `todos.user_id`, so the `AddForeignKey` below adds a second one.
// `ifNotExists: true` compares the name and does not find the first key.
// `DeduplicateTodosUserForeignKey` is the new migration that repairs it.
//
// Before that repair, this migration was edited in place because the todoapp
// database is disposable and the file is a teaching artifact. In a real app,
// never edit a migration that has already run anywhere: add a new migration
// instead.
@:railsMigration({
	timestamp: "20260101000001",
	className: "UpdateTodos",
	version: "7.1",
	models: [],
	knownModels: ["models.Todo", "models.User"]
})
class UpdateTodos extends Migration {
	public static final operations:Array<MigrationOperation> = [
		Reversible([
			ChangeColumn("todos", "title", StringColumn({nullable: false})),
			AddForeignKey("todos", "users", {
				column: "user_id",
				name: "fk_todos_users",
				ifNotExists: true,
				validate: false,
				deferrable: Deferred
			})
		], [
			RemoveForeignKeyByNameIfExists("todos", "fk_todos_users"),
			ChangeColumn("todos", "title", StringColumn({nullable: true}))
		]),
		AddColumnIfNotExists("todos", "priority", IntegerColumn({nullable: false, defaultValue: 0})),
		AddIndex("todos", "priority", {unique: false, name: "index_todos_on_priority"}),
		Reversible([
			AddCheckConstraint("todos", "priority >= 0", {name: "chk_todos_priority_non_negative", ifNotExists: true, validate: false})
		], [
			RemoveCheckConstraintIfExists("todos", "chk_todos_priority_non_negative")
		]),
		Reversible([
			AddCompositeIndex("todos", ["user_id", "priority"], {name: "index_todos_on_user_id_and_priority"}),
			RenameIndex("todos", "index_todos_on_user_id_and_priority", "index_todos_priority_by_user")
		], [
			RemoveIndexByNameIfExists("todos", "index_todos_priority_by_user")
		])
	];
}
