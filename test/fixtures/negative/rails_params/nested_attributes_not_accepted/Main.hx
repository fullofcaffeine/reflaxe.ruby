import rails.ActiveRecord.HasMany;
import rails.active_record.Base;
import rails.macros.ParamsMacro;
import rails.test.Dsl.*;
import rails.test.Request.*;
import rails.test.RequestTestCase;

@:railsModel("cards")
class Card extends Base<Card> {
	@:railsColumn
	public var boardId:Null<Int>;

	@:railsColumn
	public var title:String;
}

@:railsModel("boards")
class Board extends Base<Board> {
	@:railsColumn
	public var title:String;

	@:hasMany
	public var cards:HasMany<Card>;

	@:hasMany
	@:acceptsNestedAttributes
	public var kept:HasMany<Card>;

	@:hasMany
	@:acceptsNestedAttributes({allowDestroy: true})
	public var removable:HasMany<Card>;
}

/** The module can accept the attributes in Ruby, so there is no warning. **/
@:railsModel("lists")
@:rubyInclude(AcceptsCards)
class CardList extends Base<CardList> {
	@:railsColumn
	public var title:String;

	@:hasMany({foreignKey: "boardId"})
	public var cards:HasMany<Card>;
}

@:native("AcceptsCards")
@:rubyModule
extern class AcceptsCards {}

/** Its Ruby file can accept them. **/
@:railsModel("shelves")
extern class Shelf extends Base<Shelf> {
	@:railsColumn
	public var title:String;

	@:hasMany({foreignKey: "boardId"})
	public var cards:HasMany<Card>;
}

@:railsController
class BoardsController extends rails.action_controller.Base {
	public function create():Void {
		Board.create(ParamsMacro.requirePermit(params(), Board.railsParamKey, [], {cardsAttributes: [Card.f.title]}));
	}

	public function update():Void {
		Board.create(ParamsMacro.requirePermit(params(), Board.railsParamKey, [], {
			keptAttributes: [Card.f.title, "_destroy"],
			removableAttributes: [Card.f.title, "_destroy"]
		}));
		CardList.create(ParamsMacro.requirePermit(params(), CardList.railsParamKey, [], {cardsAttributes: [Card.f.title]}));
		Shelf.create(ParamsMacro.requirePermit(params(), Shelf.railsParamKey, [], {cardsAttributes: [Card.f.title]}));
	}
}

@:railsTest("boards_haxe_test")
class BoardsTest extends RequestTestCase {
	@:railsTests
	static function define():Void {
		test("saves the cards", () -> {
			post("/boards", {params: params(Board, {cardsAttributes: [{title: "One"}]})});
			post("/boards", {params: params(Board, {keptAttributes: [{title: "One", _destroy: true}]})});
			post("/boards", {params: params(Board, {removableAttributes: [{title: "One", _destroy: true}]})});
		});
	}
}

@:railsModel("pages")
class Page extends Base<Page> {
	@:railsColumn
	public var bookId:Null<Int>;

	@:railsColumn
	public var text:String;
}

@:railsModel("books")
class Book extends Base<Book> {
	@:railsColumn
	public var shelfId:Null<Int>;

	@:hasMany
	public var pages:HasMany<Page>;
}

@:railsModel("rooms")
class Room extends Base<Room> {
	@:railsColumn
	public var name:Null<String>;

	@:hasMany
	@:acceptsNestedAttributes
	public var books:HasMany<Book>;
}

@:railsController
class RoomsController extends rails.action_controller.Base {
	/** The room accepts books, but a book does not accept pages. **/
	public function create():Void {
		Room.create(ParamsMacro.requirePermit(params(), Room.railsParamKey, [], {booksAttributes: [Book.f.shelfId, {pagesAttributes: [Page.f.text]}]}));
	}
}

class Main {
	static function main() {
		var kept:Null<Class<BoardsTest>> = null;
		trace(kept == null);
	}
}
