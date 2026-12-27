import models.Board;
import models.Card;
import models.Cover;
import rails.action_view.HtmlNode;

@:railsTemplate("boards/wrong")
@:railsTemplateAst("render")
class WrongView {
	public static function render(board:Board, card:Card):HtmlNode {
		return
			<form_with url="/boards" scope=${Board.railsParamKey}><fields_for name=${Board.a.cards}><text_field name=${Card.f.title} /></fields_for></form_with>;
	}
}

class Main {
	static function main() {}
}
