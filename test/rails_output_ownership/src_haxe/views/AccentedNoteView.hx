package views;

import rails.action_view.HtmlNode;

// Emits a view whose text needs two, three, and four bytes per character in
// UTF-8. The manifest checksum must be taken from those bytes: a hash of the
// character codes differs, and `hxruby:check` then reports the file as edited.
@:railsTemplate("owned_notes/_accented")
@:railsTemplateAst("render")
class AccentedNoteView {
	public static function render():HtmlNode {
		return <p class="note">Café · 日本語 😀</p>;
	}
}
