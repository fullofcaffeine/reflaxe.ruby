import migrations.TableTypoCreateLogs;
import migrations.TableTypoKnownNames;

/** No report for a model table, a table that a migration creates, an `externalTables` entry,
	or a Rails-owned table with a different name. **/
class Main {
	static function main() {
		var model:Class<typomodels.Account> = null;
		var migration0:Class<TableTypoCreateLogs> = null;
		var migration1:Class<TableTypoKnownNames> = null;
		Sys.println(model != null && migration0 != null && migration1 != null);
	}
}
