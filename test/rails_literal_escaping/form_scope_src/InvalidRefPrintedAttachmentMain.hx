import views.RefPrintedAttachmentView;

// Entry point for the negative fixture `views.RefPrintedAttachmentView`.
class InvalidRefPrintedAttachmentMain {
	static function main():Void {
		var view:Class<RefPrintedAttachmentView> = RefPrintedAttachmentView;
		Sys.println(view != null);
	}
}
