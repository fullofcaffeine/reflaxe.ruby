import models.Todo;
import models.User;

/** Each statement gives a predicate a column of another model, a value of another type, or a plain String. **/
class Main {
	static function main() {
		Todo.whereIn(User.f.name, ["owner"]);
		Todo.whereIn(Todo.f.id, ["nope"]);
		Todo.whereIn("status", ["open"]);
		Todo.whereBetween(User.f.id, 1, 10);
		Todo.whereBetween(Todo.f.id, "low", "high");
		Todo.whereBetween("id", 1, 10);
		Todo.whereGt(User.f.id, 1);
		Todo.whereLte(Todo.f.id, "ten");
		Todo.whereGt("id", 1);
		Todo.whereNull(User.f.name);
		Todo.whereNotNull(Todo.f.status);
	}
}
