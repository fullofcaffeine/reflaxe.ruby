import views.ErasedTemplateView;

class Main {
	static function main() {
		Sys.println(Std.isOfType("text", ErasedTemplateView));
		var view = cast("text", ErasedTemplateView);
		Sys.println(view != null);
		try {
			throw "text";
		} catch (error:ErasedTemplateView) {
			Sys.println(error);
		}
	}
}
