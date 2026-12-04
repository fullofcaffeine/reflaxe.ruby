import views.UnsafeSinkImageTagSlashPrefixView;

// Entry point for the negative fixture `views.UnsafeSinkImageTagSlashPrefixView`.
class InvalidSinkImageTagSlashPrefixMain {
	static function main():Void {
		var view:Class<UnsafeSinkImageTagSlashPrefixView> = UnsafeSinkImageTagSlashPrefixView;
		Sys.println(view != null);
	}
}
