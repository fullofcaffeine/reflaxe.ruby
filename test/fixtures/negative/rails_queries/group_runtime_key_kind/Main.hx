import models.Todo;
import rails.active_record.GroupRuntime;

class Main {
	static function main() {
		var bad = GroupRuntime.count(Todo, "status", "unsupported");
		Sys.println(bad == null);
	}
}
