import views.UnsafeSinkHrefSlashInterpolationView;

// Entry point for the negative fixture `views.UnsafeSinkHrefSlashInterpolationView`.
class InvalidSinkHrefSlashInterpolationMain {
	static function main():Void {
		var view:Class<UnsafeSinkHrefSlashInterpolationView> = UnsafeSinkHrefSlashInterpolationView;
		Sys.println(view != null);
	}
}
