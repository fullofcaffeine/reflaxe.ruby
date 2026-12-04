import views.ErasedTemplateView;

// Negative fixture: a template class must not be used as a runtime value.
//
// RailsHx compiles `views.ErasedTemplateView` to ERB and writes no Ruby class
// for it. The assignment below would reach Ruby as `Views::ErasedTemplateView`
// and raise `uninitialized constant` at runtime. The compiler warns at this
// position, and `-D reflaxe_ruby_strict_erased_values` makes it an error.
class InvalidTemplateValueMain {
	static function main():Void {
		var view:Class<ErasedTemplateView> = ErasedTemplateView;
		Sys.println(view != null);
	}
}
