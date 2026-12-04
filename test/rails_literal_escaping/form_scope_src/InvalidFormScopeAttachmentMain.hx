import views.CrossModelAttachmentView;

// Entry point for the negative fixture `views.CrossModelAttachmentView`.
class InvalidFormScopeAttachmentMain {
	static function main():Void {
		var view:Class<CrossModelAttachmentView> = CrossModelAttachmentView;
		Sys.println(view != null);
	}
}
