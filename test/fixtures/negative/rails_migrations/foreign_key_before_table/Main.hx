import migrations.BadCreateTodosFirst;
import migrations.BadCreateUsersLater;

class Main {
	static function main() {
		var todos:Class<BadCreateTodosFirst> = null;
		var users:Class<BadCreateUsersLater> = null;
		Sys.println(todos != null && users != null);
	}
}
