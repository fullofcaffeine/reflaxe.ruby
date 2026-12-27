import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Rails before 8.2 ignores `if_not_exists` for the constraints of a SQLite
// table. A line that ends with a diagnostic code gives that warning; no other
// line gives one.

@:railsMigration({timestamp: "20260904000001", className: "AddKeys"})
class AddKeys extends Migration {
	static final operations:Array<MigrationOperation> = [
		AddForeignKey("todos", "users", {column: "user_id", ifNotExists: true}), // RHX2062
		AddForeignKey("todos", "teams", {column: "team_id"}),
		AddReferenceIfNotExists("notes", "user", {foreignKey: true}), // RHX2062
		AddReferenceIfNotExists("notes", "team", {}),
		AddCheckConstraint("notes", "length(title) > 0", {name: "notes_title", ifNotExists: true}) // RHX2062
	];
}

/** The safe form: the removal comes first. **/
@:railsMigration({timestamp: "20260904000002", className: "ReplaceKeys"})
class ReplaceKeys extends Migration {
	static final operations:Array<MigrationOperation> = [
		Reversible([
			RemoveForeignKeyIfExists("posts", "users"),
			RemoveCheckConstraintIfExists("posts", "posts_title")
		], []),
		AddForeignKey("posts", "users", {
			column: "user_id",
			ifNotExists: true
		}),
		AddCheckConstraint("posts", "length(title) > 0", {name: "posts_title", ifNotExists: true})
	];
}

@:railsMigration({timestamp: "20260904000003", className: "AddPageKey"})
class AddPageKey extends Migration {
	static final operations:Array<MigrationOperation> = [AddForeignKey("pages", "users", {column: "user_id", ifNotExists: true})];
}

/** A later migration can remove the second key, so `AddPageKey` gives no warning. **/
@:railsMigration({timestamp: "20260904000004", className: "RepairPageKey"})
class RepairPageKey extends Migration {
	static final operations:Array<MigrationOperation> = [
		RemoveForeignKeyExactly("pages", "users", {column: "user_id"}, {}),
		AddForeignKey("pages", "users", {column: "user_id"})
	];
}

class Main {
	static function main() {}
}
