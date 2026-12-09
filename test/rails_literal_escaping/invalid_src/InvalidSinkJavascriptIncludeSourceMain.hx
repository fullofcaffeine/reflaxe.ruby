import views.UnsafeSinkJavascriptIncludeSourceView;

// Entry point for the negative fixture `views.UnsafeSinkJavascriptIncludeSourceView`.
class InvalidSinkJavascriptIncludeSourceMain {
	static function main():Void {
		// The import above compiles the view. A template class has no Ruby
		// constant, so it is not used as a value here.
	}
}
