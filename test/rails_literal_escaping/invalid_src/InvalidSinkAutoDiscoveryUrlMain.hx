import views.UnsafeSinkAutoDiscoveryUrlView;

// Entry point for the negative fixture `views.UnsafeSinkAutoDiscoveryUrlView`.
class InvalidSinkAutoDiscoveryUrlMain {
	static function main():Void {
		var view:Class<UnsafeSinkAutoDiscoveryUrlView> = UnsafeSinkAutoDiscoveryUrlView;
		Sys.println(view != null);
	}
}
