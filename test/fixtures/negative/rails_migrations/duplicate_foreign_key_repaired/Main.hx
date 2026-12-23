import migrations.DuplicateKeyCreateTables;
import migrations.DuplicateKeyAddSecond;
import migrations.DuplicateKeyRepair;

/** No report: a later migration removes the keys and adds one back. **/
class Main {
	static function main() {
		var migration0:Class<DuplicateKeyCreateTables> = null;
		var migration1:Class<DuplicateKeyAddSecond> = null;
		var migration2:Class<DuplicateKeyRepair> = null;
		Sys.println(migration0 != null && migration1 != null && migration2 != null);
	}
}
