@:railsModel("regex_flag")
class RegexFlag extends rails.active_record.Base<RegexFlag> {
	@:railsColumn public var title:String;
	@:validates({format: {with: ~/^[a-z]+$/g}})
	public var titleValidation:rails.ActiveRecord.Validation<String>;
}
