package views;

import models.Todo;
import rails.action_view.HtmlNode;
import rails.action_view.Template;
import routes.Routes;

typedef TodoListLocals = {
	var todos:Array<Todo>;
	var heading:String;
}

@:railsTemplate("todos/_list")
@:railsTemplateAst("render")
class TodoListView {
	static function label(title:String):String {
		return title.toUpperCase();
	}

	public static function render(locals:TodoListLocals):HtmlNode {
		return <section>
			<h2>${label(locals.heading)}</h2>
			<a href=${Routes.todosPath()}>All todos</a>
			<for ${todo in locals.todos}>
				<a href=${Routes.todoPath(todo.id)}>${todo.title}</a>
			</for>
			<partial template=${Template.of(CardView)} locals=${{eyebrow: "Todos", title: locals.heading}} />
		</section>;
	}
}
