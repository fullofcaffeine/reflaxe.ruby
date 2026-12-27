package views.boards;

import models.Card;
import rails.action_view.HtmlNode;

@:railsTemplate("boards/_card.html.erb")
class CardView {
	public static function render(card:Card):HtmlNode {
		return <li>${card.name}</li>;
	}
}
