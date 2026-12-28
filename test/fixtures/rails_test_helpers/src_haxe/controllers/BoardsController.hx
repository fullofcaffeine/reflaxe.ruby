package controllers;

import jobs.CountCardsJob;
import mailers.BoardMailer;
import models.Board;
import models.Card;
import models.Cover;
import models.Step;
import rails.macros.ControllerDsl.*;
import rails.action_view.Template;
import rails.macros.ParamsMacro;
import rails.macros.ViewMacro;
import shared.BoardKeys;
import views.EditBoardView;

@:railsController
class BoardsController extends rails.action_controller.Base {
	public function create():Void {
		var board = Board.create(ParamsMacro.requirePermit(params(), Board.railsParamKey, [Board.f.title], {
			cardsAttributes: [Card.f.title, Card.f.state, {stepsAttributes: [Step.f.title, Step.f.doneBy]}],
			coverAttributes: [Cover.f.color]
		}));
		CountCardsJob.performLater(board.id);
		BoardMailer.withParams({title: board.title}).created().deliverLater();
		session().set(BoardKeys.lastBoardId, board.id);
		session().set(BoardKeys.recentTitles, [board.title]);
		cookies().set(BoardKeys.lastTitle, board.title);
		flash.notice("Board created");
		if (board.cards.count() == 0) {
			flash.set(BoardKeys.warning, "The board is empty");
		}
		redirectTo("/");
	}

	public function edit():Void {
		ViewMacro.renderTemplate(this, Template.of(EditBoardView), {board: Board.find(params().route("id")), newCard: Card.build({})});
	}

	public function update():Void {
		Board.find(params().route("id")).update(ParamsMacro.requirePermit(params(), Board.railsParamKey, [Board.f.title], {
			cardsAttributes: [
				Card.f.id,
				Card.f.title,
				"_destroy",
				{stepsAttributes: [Step.f.id, Step.f.title, "_destroy"]}
			],
			coverAttributes: [Cover.f.color]
		}));
		session().delete(BoardKeys.recentTitles);
		cookies().delete(BoardKeys.lastTitle);
		flash.alert("Board changed");
		redirectTo("/");
	}
}
