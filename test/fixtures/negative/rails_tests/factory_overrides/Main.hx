import models.Board;
import models.Card;
import rails.test.Factories.*;
import rails.test.FactoryTrait;

class Main {
	static function main() {
		create(Card, {titel: "Typo"});
		build(Card, {boardId: "not an Int"});
		createList(Card, 2, FactoryTrait.of(Board, "assigned"), {});
		build(String, {});
		createList(Card);
		createList(Card, "two");
	}
}
