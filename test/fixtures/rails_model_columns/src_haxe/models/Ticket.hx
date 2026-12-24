package models;

import rails.active_support.TimeWithZone;

/**
	Columns without `dbType`: the migration has the column type of the value that
	each Haxe type holds. `runtime.rb` saves and reads each one.
**/
@:railsModel("tickets")
class Ticket extends rails.active_record.Base<Ticket> {
	@:railsColumn({primaryKey: true})
	public var id:TicketCode;

	@:railsColumn({defaultValue: "open"})
	public var state:TicketState;

	@:railsColumn
	public var lastState:Null<TicketState>;

	@:railsColumn({defaultValue: 2, index: true})
	public var urgency:Urgency;

	@:railsColumn
	public var email:Email;

	@:railsColumn
	public var title:Null<Title>;

	@:railsColumn
	public var views:Null<UInt>;

	@:railsColumn
	public var weight:Null<Weight>;

	@:railsColumn
	public var closedAt:Null<TimeWithZone>;

	@:railsColumn
	public var dueOn:Null<Day>;

	@:railsColumn
	public var place:Null<Place>;

	@:railsColumn
	public var labels:Null<Array<String>>;

	/** The name of the type is a column type. Earlier releases used it, so it stays. **/
	@:railsColumn
	public var notes:Null<Text>;

	@:railsColumn({precision: 10, scale: 2})
	public var price:Null<Decimal>;
}

enum abstract TicketState(String) {
	var Open = "open";
	var Closed = "closed";
}

enum abstract Urgency(Int) from Int {
	var Low = 1;
	var High = 2;
}

abstract TicketCode(String) from String to String {}
abstract Email(String) from String to String {}
typedef Title = String;
typedef Weight = Float;
typedef Day = ruby.Date;

typedef Place = {
	city:String
}

typedef Text = String;
typedef Decimal = Float;
