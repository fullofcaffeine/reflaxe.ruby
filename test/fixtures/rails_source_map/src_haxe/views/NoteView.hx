package views;

import models.Note;
import rails.action_view.HtmlNode;

@:railsTemplate("notes/_note")
@:railsTemplateAst("render")
class NoteView {
	public static function render(note:Note):HtmlNode {
		// at:partial:+4
		return <article>
			<h2>${note.title}</h2>
			<if ${note.title == "kite"}>
				<p class=${"note is-" + note.title}>${note.broken()}</p>
			</if>
		</article>;
	}
}
