@:railsModel("misspelled_target")
class MisspelledTarget extends rails.active_record.Base<MisspelledTarget> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:validates({presence: true})
	public var titelValidation:rails.ActiveRecord.Validation<String>;
}
