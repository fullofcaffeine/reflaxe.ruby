package views;

import rails.action_view.HtmlNode;

typedef NoteTextLocals = {
	var title:String;
}

/** Uses no Haxe helper, so the runtime initializer is not written because of a view. **/
@:railsTemplate("mailers/note_mailer/note.text.erb")
@:railsTemplateAst("render")
class NoteTextView {
	public static function render(locals:NoteTextLocals):HtmlNode {
		return <p>${locals.title}</p>;
	}
}
