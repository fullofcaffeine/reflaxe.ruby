package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;
import rails.migration.MigrationOperation.CreateTableItem;

@:railsMigration({
	timestamp: "20260101000003",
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
