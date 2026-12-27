import models.Todo;

/** Each statement names a column that the model does not have, or gives it a value of another type. **/
class Main {
	static function main() {
		Todo.where({missing: "nope"});
		Todo.where({completed: "nope"});
		Todo.whereNot({missing: "nope"});
		Todo.whereNot({completed: "nope"});
		Todo.where({title: "ship"}).where({missing: "nope"});
		var relation = Todo.where({title: "ship"}).order(Todo.f.title.asc()).limit(10);
		relation.where({missing: "nope"});
		Todo.where({title: "ship"}).rewhere({missing: "nope"});
		Todo.joins(Todo.a.user).where({user: {missing: "nope"}});
		Todo.joins(Todo.a.user).where({user: {id: "nope"}});
		Todo.findBy({missing: "nope"});
		Todo.exists({missing: "nope"});
		Todo.find("nope");
		Todo.where({status: "open"}).find({id: 1});
		Todo.where({status: "open"}).offset("not an int");
	}
}
