package controllers;

import models.Board;
import models.Card;
import models.Ticket;
import rails.action_controller.PermittedParams;
import rails.macros.ControllerDsl.*;
import rails.macros.ParamsMacro;

/** Each method gives the attributes of one kind of permit list. `runtime.rb` sends the requests. **/
@:railsController
class BoardsController extends rails.action_controller.Base {
	public function short():PermittedParams<Board> {
		return permit(Board, [title, prefs, steps, cardIds]);
	}

	public function fieldRefs():PermittedParams<Board> {
		return ParamsMacro.requirePermit(params(), Board.railsParamKey, [Board.f.title, Board.f.prefs], {cardsAttributes: ["id", Card.f.data]});
	}

	/** The author names the keys of `prefs`, so only these keys arrive. **/
	public function chosenKeys():PermittedParams<Board> {
		return ParamsMacro.requirePermit(params(), Board.railsParamKey, [Board.f.prefs, {prefs: ["theme"]}]);
	}

	/** The same, with the Ruby spelling of the key. **/
	public function chosenKeysInRubySpelling():PermittedParams<Board> {
		return ParamsMacro.requirePermit(params(), Board.railsParamKey, [Board.f.viewState], {view_state: ["theme"]});
	}

	/** No JSON column: the plain Rails call. **/
	public function plain():PermittedParams<Board> {
		return permit(Board, [title]);
	}

	public function ticket():PermittedParams<Ticket> {
		return permit(Ticket, [state, place, labels]);
	}
}
