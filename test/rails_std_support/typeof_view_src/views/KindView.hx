package views;

import rails.action_view.HtmlNode;

typedef KindLocals = {
	var amount:Null<Float>;
}

/** Rendered by `rails-std-support-smoke.js` after the generated initializer ran. **/
@:railsTemplate("kinds/_kind")
@:railsTemplateAst("render")
class KindView {
	public static function render(locals:KindLocals):HtmlNode {
		return <p title=${Std.string(Type.typeof(locals.amount))}>${switch (Type.typeof(locals.amount)) {
			case TNull: "none";
			case TInt: "whole";
			case _: "other";
		}}</p>;
	}
}
