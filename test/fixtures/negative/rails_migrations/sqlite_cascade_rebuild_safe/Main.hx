import migrations.CascadeCreateTables;
import migrations.CascadeRebuildWithoutTransaction;
import migrations.CascadeRemoveKeys;
import migrations.CascadeRebuildAfterRemoval;

/** No report for a rebuild without a migration transaction, or after the keys are removed. **/
class Main {
	static function main() {
		var migration0:Class<CascadeCreateTables> = null;
		var migration1:Class<CascadeRebuildWithoutTransaction> = null;
		var migration2:Class<CascadeRemoveKeys> = null;
		var migration3:Class<CascadeRebuildAfterRemoval> = null;
		Sys.println(migration0 != null && migration1 != null && migration2 != null && migration3 != null);
	}
}
