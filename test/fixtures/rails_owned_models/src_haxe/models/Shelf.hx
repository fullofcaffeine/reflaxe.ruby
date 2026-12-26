package models;

@:railsModel("shelves")
extern class Shelf extends rails.active_record.Base<Shelf> {
	@:railsColumn({nullable: false})
	public var label:String;
}
