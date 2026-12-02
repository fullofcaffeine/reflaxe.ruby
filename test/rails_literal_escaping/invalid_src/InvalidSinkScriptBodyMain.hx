import views.UnsafeSinkScriptBodyView;

// Entry point for the negative fixture `views.UnsafeSinkScriptBodyView`.
class InvalidSinkScriptBodyMain {
	static function main():Void {
		var view:Class<UnsafeSinkScriptBodyView> = UnsafeSinkScriptBodyView;
		Sys.println(view != null);
	}
}
