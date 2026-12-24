import rails.active_record.Base;

/** The schema of today for a table that no Haxe migration creates. **/
@:railsModel("events")
class Event extends Base<Event> {
	@:railsColumn({dbType: "date"})
	public var heldOn:String;

	@:railsColumn({dbType: "json"})
	public var details:String;
}
