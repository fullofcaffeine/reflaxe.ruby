import migrations.CascadeCreateTables;
import migrations.CascadeRebuildParent;

/** Rails changes a SQLite table by copying it and dropping the old one, inside the migration
	transaction. The drop fires the ON DELETE action of the child rows: the todoapp lost every
	todo this way. The compiler reports one rebuild here, and none for the RESTRICT key of `tasks`. **/
class Main {
	static function main() {
		var migration0:Class<CascadeCreateTables> = null;
		var migration1:Class<CascadeRebuildParent> = null;
		Sys.println(migration0 != null && migration1 != null);
	}
}
