import migrations.DuplicateKeyCreateTables;
import migrations.DuplicateKeyAddSecond;

/** Rails adds a second foreign key on the same column without an error, so the compiler
	replays the migrations and reports it. It is a warning, because an existing app can hold
	the pair in migrations that it cannot edit. **/
class Main {
	static function main() {
		var migration0:Class<DuplicateKeyCreateTables> = null;
		var migration1:Class<DuplicateKeyAddSecond> = null;
		Sys.println(migration0 != null && migration1 != null);
	}
}
