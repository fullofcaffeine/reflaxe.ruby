@:railsModel("unknown_validation")
class UnknownValidation extends rails.active_record.Base<UnknownValidation> {
	@:railsColumn public var title:String;
	@:validates({present: true})
	public var titleValidation:rails.ActiveRecord.Validation<String>;
}
