@:railsModel("callback_on_variable")
class CallbackOnVariable extends rails.active_record.Base<CallbackOnVariable> {
	@:beforeSave public var title:String;
}
