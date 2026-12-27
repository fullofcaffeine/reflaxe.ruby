package views;

import models.Board;
import models.Card;
import models.Cover;
import models.Step;
import rails.action_view.HtmlNode;

typedef EditBoardLocals = {
	var board:Board;
	var newCard:Card;
}

/** One form for a board, its cards, and its cover. The last inputs add a card. **/
@:railsTemplate("boards/edit")
@:railsTemplateAst("render")
class EditBoardView {
	public static function render(locals:EditBoardLocals):HtmlNode {
		return <form_with model=${locals.board} url=${"/boards/" + locals.board.id}>
			<text_field name=${Board.f.title} />
			<fields_for name=${Board.a.cards}>
				<text_field name=${Card.f.title} />
				<field_label name="_destroy">Remove</field_label>
				<check_box name="_destroy" />
				<fields_for name=${Card.a.steps}>
					<text_field name=${Step.f.title} />
				</fields_for>
			</fields_for>
			<fields_for name=${Board.a.cards} record=${locals.newCard}>
				<text_field name=${Card.f.title} placeholder="New card" />
			</fields_for>
			<fields_for name=${Board.a.cover}>
				<text_field name=${Cover.f.color} />
			</fields_for>
			<submit>Save</submit>
		</form_with>;
	}
}
