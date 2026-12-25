import models.Board;
import models.Card;

class Main {
	static function main() {}

	static function anotherModel() {
		return Card.whereExpr(Card.f.title.eq("One").or(Board.f.title.eq("Plan")));
	}

	static function textAsPart() {
		return Card.order(Card.f.id.asc()).except(["order"]);
	}
}
