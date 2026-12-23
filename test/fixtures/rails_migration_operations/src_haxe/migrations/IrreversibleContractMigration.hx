package migrations;

import rails.migration.Migration;
import rails.migration.MigrationOperation;

@:railsMigration({
	timestamp: "20260101000045",
	className: "IrreversibleContractMigration",
	models: []
})
class IrreversibleContractMigration extends Migration {
	public static final operations:Array<MigrationOperation> = [Reversible([], [Irreversible("deleted audit rows cannot be restored")])];
}
