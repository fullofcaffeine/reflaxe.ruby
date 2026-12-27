import migrations.BadNonModelMigration;

class Main {
	static function main() {
		var migration:Class<BadNonModelMigration> = null;
		Sys.println(migration != null);
	}
}
