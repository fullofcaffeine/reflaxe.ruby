package views.admin;

import rails.action_view.HtmlNode;

typedef DeniedLocals = {
	var message:String;
}

@:railsTemplate("admin/notes/index")
@:railsTemplateAst("render")
class DeniedView {
	public static function render(locals:DeniedLocals):HtmlNode {
		return <p>${locals.message}</p>;
	}
}
