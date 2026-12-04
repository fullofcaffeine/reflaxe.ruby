import views.UnsafeSinkHrefHostPrefixView;

// Entry point for the negative fixture `views.UnsafeSinkHrefHostPrefixView`.
class InvalidSinkHrefHostPrefixMain {
	static function main():Void {
		var view:Class<UnsafeSinkHrefHostPrefixView> = UnsafeSinkHrefHostPrefixView;
		Sys.println(view != null);
	}
}
