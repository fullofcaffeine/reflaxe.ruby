import migrations.TableTypoCreateLogs;
import migrations.TableTypoKnownNames;
import migrations.TableTypoMisspelled;

/** A migration without `models` or `knownModels` has no table check, and it may name a table
	that Rails owns. So the compiler reports only a name that is one edit away from a known table. **/
class Main {
	static function main() {
		var model:Class<typomodels.Account> = null;
		var migration0:Class<TableTypoCreateLogs> = null;
		var migration1:Class<TableTypoKnownNames> = null;
		var migration2:Class<TableTypoMisspelled> = null;
		Sys.println(model != null && migration0 != null && migration1 != null && migration2 != null);
	}
}
