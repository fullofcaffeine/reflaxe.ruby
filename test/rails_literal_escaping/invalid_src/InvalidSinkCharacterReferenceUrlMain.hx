import views.UnsafeSinkCharacterReferenceUrlView;

// Entry point for the negative fixture `views.UnsafeSinkCharacterReferenceUrlView`.
class InvalidSinkCharacterReferenceUrlMain {
	static function main():Void {
		var view:Class<UnsafeSinkCharacterReferenceUrlView> = UnsafeSinkCharacterReferenceUrlView;
		Sys.println(view != null);
	}
}
