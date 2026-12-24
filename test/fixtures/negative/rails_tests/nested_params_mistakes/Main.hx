import models.Board;
import rails.test.Assert.*;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;

@:railsTest("wrong_haxe_test")
class WrongTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("the attributes of an association", () -> {
			post("/boards", {params: params(Board, {cardsAttributes: [{titel: "One"}]})});
			post("/boards", {params: params(Board, {cardsAttributes: [{title: 1}]})});
			post("/boards", {params: params(Board, {cardsAttributes: {title: "One"}})});
			post("/boards", {params: params(Board, {coverAttributes: [{color: "red"}]})});
			post("/boards", {params: params(Board, {ownerAttributes: {title: "One"}})});
			post("/boards", {params: params(Board, {titleAttributes: {title: "One"}})});
			post("/boards", {params: params(Board, {_destroy: true})});
			post("/boards", {params: params(Board, {cardsAttributes: [{id: 1, _destroy: 1}]})});
		});
	}
}

class Main {
	static function main() {
		var kept:Null<Class<WrongTest>> = null;
		trace(kept == null);
	}
}
