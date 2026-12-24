package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// The foreign key has no `onDelete: Cascade` on purpose. SQLite changes a
// column with a new copy of the table and drops the old one. For `users`, that
// would delete each todo. Haxe reports such a pair with warning RHX2014.
//
// `CreateTodos` already made a foreign key on `todos.user_id`, so this one is
// the second. `DeduplicateTodosUserForeignKey` repairs that.
@:railsMigration({
	timestamp: "20260101000001",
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
		// Rails before 8.2 ignores `ifNotExists` for a check constraint on SQLite,
		// so the migration removes an existing one first.
		Reversible([RemoveCheckConstraintIfExists("todos", "chk_todos_priority_non_negative")], []),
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
