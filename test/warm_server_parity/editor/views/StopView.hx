package views;

import rails.action_view.HtmlNode;
import rails.action_view.Slot;

typedef StopLocals = {
	var city:String;
	var body:Slot;
}

@:railsTemplate("trips/_stop")
@:railsTemplateAst("render")
class StopView {
	public static function render(locals:StopLocals):HtmlNode {
		return <li><b>${locals.city}</b>${locals.body}</li>;
	}
}
