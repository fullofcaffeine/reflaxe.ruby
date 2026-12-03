package views;

import rails.action_view.HtmlNode;

typedef NoteLocals = {
	var title:String;
}

// Emits `app/views/notes/_note.html.erb`.

@:railsTemplate("notes/_note")
@:railsTemplateAst("render")
class NoteView {
	public static function render(locals:NoteLocals):HtmlNode {
		return <p class="note">${locals.title}</p>;
	}
}
