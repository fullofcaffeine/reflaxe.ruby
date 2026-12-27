package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

// Replaces the unnamed foreign key of `CreateBlog` with a named one. Rails
// restores the unnamed key on rollback, without a `Reversible`.
@:railsMigration({
	timestamp: "20260401000005",
	className: "NameOwnerForeignKey",
	version: "7.1",
	knownModels: ["models.Post", "models.User"]
})
class NameOwnerForeignKey extends Migration {
	static final operations:Array<MigrationOperation> = [
		RemoveForeignKeyExactly("posts", "users", {column: "owner_id"}, {}),
		AddForeignKey("posts", "users", {column: "owner_id", name: "fk_posts_owner"})
	];
}
