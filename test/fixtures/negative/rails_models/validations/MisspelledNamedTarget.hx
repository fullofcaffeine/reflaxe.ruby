@:railsModel("misspelled_named_target")
class MisspelledNamedTarget extends rails.active_record.Base<MisspelledNamedTarget> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;
	@:validates("titel", {presence: true})
	public var titleRule:rails.ActiveRecord.Validation<String>;
}
