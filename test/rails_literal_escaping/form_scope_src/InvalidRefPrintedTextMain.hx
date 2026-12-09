import views.RefPrintedTextView;

// Entry point for the negative fixture `views.RefPrintedTextView`.
class InvalidRefPrintedTextMain {
	static function main():Void {
		var view:Class<RefPrintedTextView> = RefPrintedTextView;
		Sys.println(view != null);
	}
}
