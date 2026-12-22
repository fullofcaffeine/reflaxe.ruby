package views;

import rails.action_view.HtmlNode;

typedef CityLocals = {
	var city:String;
}

@:railsTemplate("trips/_city")
@:railsTemplateAst("render")
class CityView {
	public static function render(locals:CityLocals):HtmlNode {
		return <b>${locals.city}</b>;
	}
}
