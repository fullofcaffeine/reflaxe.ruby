import models.Board;
import models.Cover;
import rails.action_view.HtmlNode;

@:railsTemplate("boards/wrong")
@:railsTemplateAst("render")
class WrongView {
	public static function render(board:Board):HtmlNode {
		return
			<form_with model=${board} url="/boards"><fields_for name=${Board.a.cover}><text_field name=${Cover.f.color} /><check_box name="_destroy" /></fields_for><fields_for name=${Board.a.cards}><check_box name="_destroy" /></fields_for></form_with>;
	}
}

class Main {
	static function main() {}
}
