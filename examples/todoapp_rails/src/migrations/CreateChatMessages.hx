package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

// Chat messages migration snapshot.
//
// Demonstrates: adding a production-style feature table as an immutable Haxe
// migration operation snapshot.
// Type safety: `CreateTable`, `Column`, `Reference`, and `Index` keep the table
// shape explicit and named; `knownModels` checks the `Index` column names
// against `models.ChatMessage`. As in `CreateTodos`, the names that a
// `CreateTable` defines are not compared with the model.
// IntelliSense: editors should complete migration operation constructors and
// typed option fields.
// Ruby/Rails output: a timestamped ActiveRecord migration for `chat_messages`.
@:railsMigration({
	timestamp: "20260101000003",
	className: "CreateChatMessages",
	version: "7.1",
	models: [],
	knownModels: ["models.ChatMessage", "models.User"]
})
class CreateChatMessages extends Migration {
	public static final operations:Array<MigrationOperation> = [
		CreateTable("chat_messages", {
			columns: [
				Column("body", TextColumn({nullable: false})),
				Reference("user", {nullable: false, foreignKeyName: "fk_chat_messages_users"}),
				Index(["user_id", "id"], {})
			],
			timestamps: true
		})
	];
}
