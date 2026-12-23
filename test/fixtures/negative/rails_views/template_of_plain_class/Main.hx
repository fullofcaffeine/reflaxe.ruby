import rails.action_view.H;
import rails.action_view.HtmlNode;
import rails.action_view.Template;

@:railsTemplate("todos/bad_template_ref")
@:railsTemplateAst("render")
class BadTemplateRefView {
	public static function render():HtmlNode {
		return H.partial(Template.of(PlainView), {title: "bad"});
	}
}

class PlainView {}

class Main {
	static function main() {}
}
