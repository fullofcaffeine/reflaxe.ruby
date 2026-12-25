import models.Board;
import models.Card;
import rails.action_view.HtmlNode;

@:railsTemplate("boards/wrong")
@:railsTemplateAst("render")
class WrongView {
	public static function render(card:Card):HtmlNode {
		return <form_with model=${card} url="/cards"><text_field name=${Board.f.title} /><text_field name=${Card.f.title} /></form_with>;
	}
}

class Main {
	static function main() {}
}
