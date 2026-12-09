import views.RefPrintedAttributeView;

// Entry point for the negative fixture `views.RefPrintedAttributeView`.
class InvalidRefPrintedAttributeMain {
	static function main():Void {
		var view:Class<RefPrintedAttributeView> = RefPrintedAttributeView;
		Sys.println(view != null);
	}
}
