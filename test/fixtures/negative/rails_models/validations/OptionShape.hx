@:railsModel("option_shape")
class OptionShape extends rails.active_record.Base<OptionShape> {
	@:railsColumn public var title:String;
	@:validates({length: true})
	public var titleValidation:rails.ActiveRecord.Validation<String>;
}
