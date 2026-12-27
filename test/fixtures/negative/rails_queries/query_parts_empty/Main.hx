import models.Card;

class Main {
	static function main() {
		trace(same().count());
	}

	static function same() {
		return Card.order(Card.f.id.asc()).except([]);
	}
}
