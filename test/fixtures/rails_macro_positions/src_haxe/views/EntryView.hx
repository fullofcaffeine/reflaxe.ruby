package views;

import rails.action_view.HtmlNode;

typedef EntryLocals = {
	var name:String;
}

@:railsTemplate("entries/show")
@:railsTemplateAst("render")
class EntryView {
	public static function render(locals:EntryLocals):HtmlNode {
		return <p>${locals.name}</p>;
	}
}
