import rails.action_view.HtmlNode;

typedef LinkLocals = {url:String, name:String, id:Int};

/** The second URL of the list is a script. **/
@:railsTemplate("links/_icon")
@:railsTemplateAst("render")
class IconView {
	public static function render(locals:LinkLocals):HtmlNode {
		return <svg><a href="/start"><animate attributeName="href" values="/a; javascript:alert(1)" dur="4s" /></a></svg>;
	}
}

class Main {
	static function main() {}
}
