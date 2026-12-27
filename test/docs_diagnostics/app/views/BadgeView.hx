package views;

import rails.action_view.HtmlNode;

typedef BadgeLocals = {
	var user:{name:String};
}

@:railsTemplate("badges/_badge")
@:railsTemplateAst("render")
class BadgeView {
	public static function render(locals:BadgeLocals):HtmlNode {
		return <span>${locals.user.name}</span>;
	}
}
