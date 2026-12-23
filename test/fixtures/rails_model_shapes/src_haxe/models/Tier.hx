package models;

// A column with an initial value and no constructor.
@:railsModel("tiers")
class Tier extends rails.active_record.Base<Tier> {
	@:railsColumn public var name = "basic";
}
