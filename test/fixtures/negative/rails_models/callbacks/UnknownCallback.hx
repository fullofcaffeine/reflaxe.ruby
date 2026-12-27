@:railsModel("unknown_callback")
class UnknownCallback extends rails.active_record.Base<UnknownCallback> {
	@:railsCallback("before_magic") public function normalizeTitle():Void {}
}
