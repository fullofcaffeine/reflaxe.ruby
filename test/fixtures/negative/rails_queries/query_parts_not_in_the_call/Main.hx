import models.Card;
import rails.active_record.QueryPart;

class Main {
	static function main() {
		trace(without([QueryPart.order]).count());
	}

	static function without(parts:Array<QueryPart>) {
		return Card.order(Card.f.id.asc()).except(parts);
	}
}
