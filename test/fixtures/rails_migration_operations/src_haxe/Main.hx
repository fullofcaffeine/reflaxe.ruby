import migrations.CreateVisits;
import migrations.DropTableMigration;
import migrations.ExactRemovalContractMigration;
import migrations.ExternalTableMigration;
import migrations.HistoricalAddColumnMigration;
import migrations.IrreversibleContractMigration;
import migrations.SnapshotOperationsMigration;

class Main {
	static function main() {
		var createVisits:Class<CreateVisits> = null;
		var dropTableMigration:Class<DropTableMigration> = null;
		var exactRemovalContractMigration:Class<ExactRemovalContractMigration> = null;
		var externalTableMigration:Class<ExternalTableMigration> = null;
		var historicalAddColumnMigration:Class<HistoricalAddColumnMigration> = null;
		var irreversibleContractMigration:Class<IrreversibleContractMigration> = null;
		var snapshotOperationsMigration:Class<SnapshotOperationsMigration> = null;
	}
}
