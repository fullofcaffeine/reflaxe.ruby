@:railsModel("callback_with_argument")
class CallbackWithArgument extends rails.active_record.Base<CallbackWithArgument> {
	@:beforeSave public function normalizeTitle(value:String):Void {}
}
