import views.UnsafeSinkLiteralScriptUrlView;

// Entry point for the negative fixture `views.UnsafeSinkLiteralScriptUrlView`.
class InvalidSinkLiteralScriptUrlMain {
	static function main():Void {
		var view:Class<UnsafeSinkLiteralScriptUrlView> = UnsafeSinkLiteralScriptUrlView;
		Sys.println(view != null);
	}
}
