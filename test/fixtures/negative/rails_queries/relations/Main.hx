import models.Todo;
import models.User;
import rails.active_record.Association;
import rails.active_record.Order;

/** Each statement combines a relation with a column, an association, or a relation of another model. **/
class Main {
	static function main() {
		Todo.includes(User.a.todos);
		Todo.includes(Association.nested(Todo.a.user, Todo.a.user));
		Todo.where({status: "open"}).or(User.where({name: "owner"}));
		Todo.where({status: "open"}).merge(User.where({name: "owner"}));
		Todo.reorder(Order.many([Todo.f.title.asc(), User.f.name.asc()]));
		Todo.select(User.f.name);
		Todo.pluck(User.f.name);
		Todo.maximum(User.f.name);
		Todo.sum(Todo.f.title);
	}
}
