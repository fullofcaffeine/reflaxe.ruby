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
		return ParamsMacro.requirePermit(params(), Board.railsParamKey, [Board.f.title, Board.f.prefs], {cardsAttributes: ["id", Card.f.data, Card.f.steps]});
	}

	/** A JSON value from Haxe code: the size before and after the row is read again. **/
	public function written():Array<Null<Int>> {
		var board = Board.create({title: "Written", prefs: {theme: "dark", fontSize: 12}});
		return [board.prefs.fontSize, Board.where({title: "Written"}).last().prefs.fontSize];
	}

	/** The author names the keys of `prefs`, so only these keys arrive. **/
	public function chosenKeys():PermittedParams<Board> {
		return ParamsMacro.requirePermit(params(), Board.railsParamKey, [Board.f.prefs, {prefs: ["theme"]}]);
	}

	/** A key of several words keeps its Haxe name, as in the stored value. **/
	public function chosenKeysOfSeveralWords():PermittedParams<Board> {
		return ParamsMacro.requirePermit(params(), Board.railsParamKey, [], {prefs: ["fontSize"], cardsAttributes: [{steps: ["dueOn"], data: ["dueOn"]}]});
	}

	/** A key inside a list of a JSON value. **/
	public function chosenKeysOfParts():PermittedParams<Board> {
		return ParamsMacro.requirePermit(params(), Board.railsParamKey, [], {cardsAttributes: [{steps: [{parts: ["partName"]}]}]});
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
