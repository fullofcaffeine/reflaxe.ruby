import views.UnsafeSinkSrcdocExpressionView;

// Entry point for the negative fixture `views.UnsafeSinkSrcdocExpressionView`.
class InvalidSinkSrcdocExpressionMain {
	static function main():Void {
		var view:Class<UnsafeSinkSrcdocExpressionView> = UnsafeSinkSrcdocExpressionView;
		Sys.println(view != null);
	}
}
