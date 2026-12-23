package views;

import models.Todo;
import models.User;
import rails.action_view.HtmlNode;
import rails.action_view.SafeCss;
import rails.action_view.SafeSrcset;
import rails.action_view.SafeUrl;
import rails.action_view.Template;
import routes.Routes;
import views.CardView.CardLocals;

typedef SnippetLocals = {
	var accent:String;
	var archived:Bool;
	var avatarUrl:String;
	var code:String;
	var count:Int;
	var document:String;
	var image:String;
	var images:String;
	var layer:Int;
	var name:String;
	var next:String;
	var page:String;
	var path:String;
	var scriptName:String;
	var scriptUrl:String;
	var slug:String;
	var themeName:String;
	var themeUrl:String;
	var todo:Todo;
	var user:User;
	var videoId:String;
	var videoUrl:String;
	var website:String;
}

// A snippet of markup takes the place of the paragraph, and a snippet with its
// own `return` takes the place of the whole statement.

@:railsTemplate("snippets/_snippet")
@:railsTemplateAst("render")
class SnippetView {
	public static function render(locals:SnippetLocals):HtmlNode {
		return <div><p>snippet</p></div>;
	}
}
