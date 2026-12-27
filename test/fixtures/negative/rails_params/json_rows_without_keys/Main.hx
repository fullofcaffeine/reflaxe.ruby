import rails.ActiveRecord.HasMany;
import rails.active_record.Base;
import rails.macros.ParamsMacro;

typedef Part = {name:String, ?parts:Array<Part>};

@:railsModel("cards")
class Card extends Base<Card> {
	@:railsColumn({dbType: "json"})
	public var open:Array<Dynamic>;

	@:railsColumn({dbType: "json"})
	public var tree:Array<Part>;

	@:railsColumn({dbType: "json"})
	public var grid:Array<Array<Int>>;

	/** No warning: the keys are in the type, or the column holds an object or plain values. **/
	@:railsColumn({dbType: "json"})
	public var steps:Array<{title:String}>;

	@:railsColumn({dbType: "json"})
	public var data:Null<{}>;

	@:railsColumn({dbType: "json"})
	public var tags:Array<String>;
}

@:railsModel("boards")
class Board extends Base<Board> {
	@:railsColumn
	public var title:String;

	/** An initializer of the app accepts the attributes. **/
	@:hasMany
	@:acceptsNestedAttributes({external: true})
	public var cards:HasMany<Card>;
}

@:railsController
class BoardsController extends rails.action_controller.Base {
	public function create():Void {
		Board.create(ParamsMacro.requirePermit(params(), Board.railsParamKey, [], {
			cardsAttributes: [
				Card.f.open,
				Card.f.tree,
				Card.f.grid,
				Card.f.steps,
				Card.f.data,
				Card.f.tags,
				"_destroy"
			]
		}));
	}

	/** The author names the keys. **/
	public function update():Void {
		Board.create(ParamsMacro.requirePermit(params(), Board.railsParamKey, [], {cardsAttributes: [{open: ["name"]}]}));
	}
}

class Main {
	static function main() {}
}
