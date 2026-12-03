package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkAudioTagSourceLocals = {
	var clipUrl:String;
}

// Negative fixture: this file must NOT compile.
//
// The `audio_tag` source follows the URL rule, like every media helper.

@:railsTemplate("invalid/_unsafe_sink_audio_tag_source")
@:railsTemplateAst("render")
class UnsafeSinkAudioTagSourceView {
	public static function render(locals:UnsafeSinkAudioTagSourceLocals):HtmlNode {
		return <audio_tag src=${locals.clipUrl} controls=${true} />;
	}
}
