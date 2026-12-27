@:railsModel("unknown_target")
class UnknownTarget extends rails.active_record.Base<UnknownTarget> {
	@:railsColumn public var title:String;
	@:validates({presence: true})
	public var missingValidation:rails.ActiveRecord.Validation<String>;
}
