import rails.ActiveRecord.BelongsTo;
import rails.ActiveRecord.HasMany;
import rails.active_record.Base;

/** The build macro of an interface runs before the macro of a model, and it leads to another model. **/
@:autoBuild(ReadsBoard.build())
interface HasBoard {}

@:railsModel("boards")
class Board extends Base<Board> {
	@:railsColumn
	public var title:Null<String>;

	@:hasMany
	@:acceptsNestedAttributes
	public var cards:HasMany<Card>;
}

@:railsModel("cards")
class Card extends Base<Card> implements HasBoard {
	@:railsColumn
	public var boardId:Null<Int>;

	@:railsColumn
	public var state:CardState;

	@:hasMany
	@:acceptsNestedAttributes({allowDestroy: true})
	public var steps:HasMany<Step>;

	@:belongsTo({optional: true})
	@:acceptsNestedAttributes
	public var owner:BelongsTo<Owner>;

	@:railsColumn
	public var ownerId:Null<Int>;
}

@:railsEnum
enum abstract CardState(String) {
	var Open = "open";
}

@:railsModel("steps")
class Step extends Base<Step> {
	@:railsColumn
	public var cardId:Null<Int>;

	@:railsColumn
	public var doneBy:Null<String>;
}

@:railsModel("owners")
class Owner extends Base<Owner> {
	@:railsColumn
	public var name:Null<String>;
}

/** The rows have the columns and the nested attributes of their own model, and no others. **/
class Main {
	static function main() {
		Board.create({
			cardsAttributes: [
				{state: Open, stepsAttributes: [{doneBy: "Ada", _destroy: true}], ownerAttributes: {name: "Bo"}}
			]
		});
		Card.create({stepsAttributes: [{doneBy: "Ada"}], ownerAttributes: {name: "Bo"}});
	}

	static function columnOfAnotherModel() {
		Board.create({cardsAttributes: [{doneBy: "Ada"}]});
	}

	static function destroyIsNotAllowed() {
		Board.create({cardsAttributes: [{ownerAttributes: {_destroy: true}}]});
	}

	static function oneOwner() {
		Board.create({cardsAttributes: [{ownerAttributes: [{name: "Bo"}]}]});
	}
}
