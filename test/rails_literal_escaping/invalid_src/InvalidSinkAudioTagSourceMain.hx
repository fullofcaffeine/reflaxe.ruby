import views.UnsafeSinkAudioTagSourceView;

// Entry point for the negative fixture `views.UnsafeSinkAudioTagSourceView`.
class InvalidSinkAudioTagSourceMain {
	static function main():Void {
		var view:Class<UnsafeSinkAudioTagSourceView> = UnsafeSinkAudioTagSourceView;
		Sys.println(view != null);
	}
}
