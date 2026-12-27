package views;

import rails.action_view.HtmlNode;

@:railsTemplate("board_mailer/created.text.erb")
@:railsTemplateAst("render")
class CreatedTextView {
	public static function render(title:String):HtmlNode {
		return <>New board: ${title}</>;
	}
}
