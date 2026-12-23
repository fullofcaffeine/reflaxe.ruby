@:railsModel("validation_of_other_type")
class ValidationOfOtherType extends rails.active_record.Base<ValidationOfOtherType> {
	@:railsColumn public var title:String;
	@:validates({presence: true})
	public var titleValidation:rails.ActiveRecord.Validation<Int>;
}
