import rails.action_view.HtmlNode;
import rails.action_view.SafeUrl;

typedef LinkLocals = {url:String, name:String, id:Int};

/** A `;` in the value starts another URL, so SafeUrl.checked is not enough. **/
@:railsTemplate("links/_icon")
@:railsTemplateAst("render")
class IconView {
	public static function render(locals:LinkLocals):HtmlNode {
		return <svg><a href="/start"><animate attributeName="href" values=${SafeUrl.checked(locals.url)} dur="4s" /></a></svg>;
	}
}

class Main {
	static function main() {}
}
