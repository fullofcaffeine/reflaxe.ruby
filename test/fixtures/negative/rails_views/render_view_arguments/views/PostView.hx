package views;

@:railsTemplate("posts/show")
@:railsTemplateAst("render")
class PostView {
	public static function render(title:String):rails.action_view.HtmlNode {
		return <h1>${title}</h1>;
	}
}
