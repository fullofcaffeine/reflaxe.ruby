import views.UnsafeSinkScriptSrcCheckedUrlView;

// Entry point for the negative fixture `views.UnsafeSinkScriptSrcCheckedUrlView`.
class InvalidSinkScriptSrcCheckedUrlMain {
	static function main():Void {
		var view:Class<UnsafeSinkScriptSrcCheckedUrlView> = UnsafeSinkScriptSrcCheckedUrlView;
		Sys.println(view != null);
	}
}
