package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000044",
	className: "ExactRemovalContractMigration",
	models: []
})
class ExactRemovalContractMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [
		RemoveIndexExactly("widgets", ["owner_id", "status"], {unique: true, name: "index_widgets_owner_status"}, {ifExists: true}),
		RemoveForeignKeyExactly("widgets", "owners", {
			column: "owner_id",
			name: "fk_widgets_owners",
			onDelete: Cascade,
			deferrable: Deferred,
			validate: false
		}, {ifExists: true})
	];
}
