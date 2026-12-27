@:railsModel("misspelled_validation")
class MisspelledValidation extends rails.active_record.Base<MisspelledValidation> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:validates({presense: true})
	public var titleValidation:rails.ActiveRecord.Validation<String>;
}
