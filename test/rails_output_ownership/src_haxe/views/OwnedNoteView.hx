package views;

import rails.action_view.HtmlNode;

typedef OwnedNoteLocals = {
	var title:String;
}

// Emits `app/views/owned_notes/_note.html.erb`. The first line of the emitted
// file is the RailsHx generated header, an ERB comment.

@:railsTemplate("owned_notes/_note")
@:railsTemplateAst("render")
class OwnedNoteView {
	public static function render(locals:OwnedNoteLocals):HtmlNode {
		return <p class="note">${locals.title}</p>;
	}
}
