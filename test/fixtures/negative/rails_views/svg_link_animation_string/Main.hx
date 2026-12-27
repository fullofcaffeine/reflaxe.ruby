import rails.action_view.HtmlNode;

typedef LinkLocals = {url:String, name:String, id:Int};

/** The animation gives the link another URL, and a person clicks it. **/
@:railsTemplate("links/_icon")
@:railsTemplateAst("render")
class IconView {
	public static function render(locals:LinkLocals):HtmlNode {
		return <svg><a href="/start"><set attributeName="href" to=${locals.url} begin="2s" /></a></svg>;
	}
}

class Main {
	static function main() {}
}
