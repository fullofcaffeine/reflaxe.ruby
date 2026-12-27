import models.Board;
import models.Card;
import models.Cover;
import rails.active_record.NestedValues;

/** `create` and `update` check the rows of nested attributes. **/
class Main {
	static function main() {}

	static function unknownColumn() {
		Board.create({cardsAttributes: [{titel: "One"}]});
	}

	static function wrongValue() {
		Board.create({cardsAttributes: [{title: 1}]});
	}

	static function oneRecordForAList() {
		Board.create({cardsAttributes: {title: "One"}});
	}

	static function destroyIsNotAllowed(board:Board) {
		board.update({coverAttributes: {_destroy: true}});
	}

	static function notAccepted(card:Card) {
		card.update({boardAttributes: {title: "Plan"}});
	}

	static function valuesOfAnotherModel(values:NestedValues<Cover>) {
		return values.isBlank(Card.f.title);
	}

	static function noField(values:NestedValues<Cover>) {
		return values.isBlank("color");
	}

	static function insideAnotherRow() {
		Board.create({cardsAttributes: [{stepsAttributes: [{titel: "Draw"}]}]});
	}

	static function onlyAtTheTop(board:Board) {
		board.update({cardsAttributes: [{coverAttributes: {color: "red"}}]});
	}
}
