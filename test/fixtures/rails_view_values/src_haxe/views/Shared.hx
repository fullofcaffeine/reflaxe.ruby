package views;

import rails.action_view.HtmlNode;

/** A view whose static members other views use. **/
@:railsTemplate("values/_shared")
@:railsTemplateAst("render")
class Shared {
	public static final SIZES = ["S", "<L>"];

	public static function quoted(value:String):String {
		return "<" + value + ">";
	}

	public static function tagged(kind:String = "x"):String {
		return "[" + kind + "]";
	}

	public static function render(locals:{}):HtmlNode {
		return <p>shared</p>;
	}
}
