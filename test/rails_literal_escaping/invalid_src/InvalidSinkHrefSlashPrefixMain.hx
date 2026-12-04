import views.UnsafeSinkHrefSlashPrefixView;

// Entry point for the negative fixture `views.UnsafeSinkHrefSlashPrefixView`.
class InvalidSinkHrefSlashPrefixMain {
	static function main():Void {
		var view:Class<UnsafeSinkHrefSlashPrefixView> = UnsafeSinkHrefSlashPrefixView;
		Sys.println(view != null);
	}
}
