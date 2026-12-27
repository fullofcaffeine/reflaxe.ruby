package views;

import models.Note;
import rails.action_view.HtmlNode;
import rails.action_view.Template;

@:railsTemplate("notes/view")
@:railsTemplateAst("render")
class NotesView {
	public static function render(notes:Array<Note>):HtmlNode {
		// at:page:+7
		return <main>
			<h1>Notes</h1>
			<if ${notes.length > 0}>
				<ul>
					<for ${note in notes}>
						<li>${note.title}</li>
						<partial template=${Template.of(NoteView)} locals=${{note: note}} />
					</for>
				</ul>
			</if>
		</main>;
	}
}
