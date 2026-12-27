import models.Todo;
import models.User;
import rails.active_record.Aggregate;
import rails.active_record.Group;
import rails.active_record.Projection;

/** Each statement gives Projection or Group an argument that it does not accept. **/
class Main {
	static function main() {
		Projection.pluck(Todo, {id: Todo.f.id, name: User.f.name});
		Projection.pluck(Todo, {});
		Projection.group(Todo, Todo.f.status, {status: Todo.f.status, userCount: Aggregate.count(User.f.id)});
		Projection.group(Todo, Todo.f.status, {status: Todo.f.status, todoCount: "COUNT(*)"});
		Projection.group(Todo, Todo.f.status, {title: Todo.f.title, todoCount: Aggregate.count(Todo.f.id)});
		Group.count(Todo, User.f.name);
		Group.count(Todo, Todo.f.completed);
		Group.countHaving(Todo, Todo.f.status, Aggregate.count(User.f.id).gt(1));
		Group.countHaving(Todo, Todo.f.status, "COUNT(*) > 1");
	}
}
