import views.UnsafeSinkStyleExpressionView;

// Entry point for the negative fixture `views.UnsafeSinkStyleExpressionView`.
class InvalidSinkStyleExpressionMain {
	static function main():Void {
		// The import above compiles the view. A template class has no Ruby
		// constant, so it is not used as a value here.
	}
}
