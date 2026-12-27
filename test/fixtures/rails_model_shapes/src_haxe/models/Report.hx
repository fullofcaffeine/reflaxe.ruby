package models;

// Static variables whose names Active Record does not use become class-level accessors.
@:railsModel("reports")
class Report extends rails.active_record.Base<Report> {
	@:railsColumn public var title:String;

	public static var limitValue:Int = 10;
	public static var name:String = "report";
}
