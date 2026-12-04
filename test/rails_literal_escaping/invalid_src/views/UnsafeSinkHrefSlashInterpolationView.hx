package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkHrefSlashInterpolationLocals = {
	var section:String;
	var noteId:Int;
}

// Negative fixture: this file must NOT compile.
//
// String interpolation is the same concatenation: the literal before
// `section` is a lone `/`, so `/evil.example` as the section gives
// `//evil.example/notes/1`. The literal text after the value does not help.

@:railsTemplate("invalid/_unsafe_sink_href_slash_interpolation")
@:railsTemplateAst("render")
class UnsafeSinkHrefSlashInterpolationView {
	public static function render(locals:UnsafeSinkHrefSlashInterpolationLocals):HtmlNode {
		return <a href=${'/${locals.section}/notes/${locals.noteId}'}>Note</a>;
	}
}
