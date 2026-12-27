@:railsModel("misspelled_callback")
class MisspelledCallback extends rails.active_record.Base<MisspelledCallback> {
	@:railsColumn public var title:String;
	@:railsColumn public var userId:Int;

	@:railsCallback("after_comit")
	public function audit():Void {}
}
