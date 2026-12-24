package controllers;

import jobs.CountCardsJob;
import mailers.BoardMailer;
import models.Board;
import models.Card;
import models.Cover;
import rails.macros.ControllerDsl.*;
import rails.macros.ParamsMacro;
import shared.BoardKeys;

@:railsController
class BoardsController extends rails.action_controller.Base {
	public function create():Void {
		var board = Board.create(ParamsMacro.requirePermit(params(), Board.railsParamKey, [Board.f.title], {
			cardsAttributes: [Card.f.title, Card.f.state],
			coverAttributes: [Cover.f.color]
		}));
		CountCardsJob.performLater(board.id);
		BoardMailer.withParams({title: board.title}).created().deliverLater();
		session().set(BoardKeys.lastBoardId, board.id);
		session().set(BoardKeys.recentTitles, [board.title]);
		flash.notice("Board created");
		if (board.cards.count() == 0) {
			flash.set(BoardKeys.warning, "The board is empty");
		}
		redirectTo("/");
	}

	public function update():Void {
		Board.find(params().route("id")).update(ParamsMacro.requirePermit(params(), Board.railsParamKey, [Board.f.title], {
			cardsAttributes: [Card.f.id, Card.f.title, "_destroy"]
		}));
		session().delete(BoardKeys.recentTitles);
		flash.alert("Board changed");
		redirectTo("/");
	}
}
