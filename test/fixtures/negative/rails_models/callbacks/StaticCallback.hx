@:railsModel("static_callback")
class StaticCallback extends rails.active_record.Base<StaticCallback> {
	@:beforeSave public static function normalizeTitle():Void {}
}
