package models;

// A singular `resource(Profile, ...)` route target. The declared column types
// the model's query criteria (see `Post`).
@:railsModel("profiles")
class Profile extends rails.active_record.Base<Profile> {
	@:railsColumn public var displayName:String;
}
