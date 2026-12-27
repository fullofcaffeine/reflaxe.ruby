package models;

@:railsModel("visits")
class Visit extends rails.active_record.Base<Visit> {
	@:railsColumn({dbType: "date"}) public var seenOn:String;
}
