package views;

import models.Todo;
import rails.action_view.HtmlNode;
import routes.Routes;

typedef TodoFormLocals = {
	var hint:String;
}

@:railsTemplate("todos/_form")
@:railsTemplateAst("render")
class TodoFormView {
	public static function render(locals:TodoFormLocals):HtmlNode {
		return <section>
			<p>${locals.hint}</p>
			<form_with url=${Routes.todosPath()} scope=${Todo.railsParamKey}>
				<text_field name=${Todo.f.title} />
			</form_with>
		</section>;
	}
}
