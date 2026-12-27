import rails.action_view.H;
import rails.action_view.HtmlNode;

@:railsTemplate("todos/invalid_checked_attrs")
@:railsTemplateAst("render")
class InvalidCheckedAttrView {
	public static function render():HtmlNode {
		return H.el("div", [H.aria("aria-live", "polite")], []);
	}
}

class Main {
	static function main() {}
}
