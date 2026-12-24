import rails.active_record.Base;

@:railsModel("cards")
class Card extends Base<Card> {
	@:railsColumn
	public var ownerId:Int;
}
