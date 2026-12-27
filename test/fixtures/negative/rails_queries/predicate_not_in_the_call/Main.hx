import models.Card;
import rails.active_record.Predicate;

class Main {
	static function main() {
		trace(either(null).count());
	}

	static function either(other:Predicate<Card>) {
		return Card.whereExpr(Card.f.title.eq("One").or(other));
	}
}
