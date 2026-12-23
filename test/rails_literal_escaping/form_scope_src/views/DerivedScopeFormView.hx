package views;

import models.ScopeAuthor;
import models.ScopeNote;
import rails.action_view.HtmlNode;

typedef DerivedScopeFormLocals = {
	var note:ScopeNote;
	var authors:Array<ScopeAuthor>;
}

// Positive fixture: this file must compile to the exact ERB that the smoke
// test lists.
//
// A record-bound form without `scope` takes the param key of the model of its
// record. The type of the record can come from a local, or from the binder of a
// `<for>`, which Haxe infers. The field tags keep the form-scope rule.

@:railsTemplate("scope/_derived_scope_form")
@:railsTemplateAst("render")
class DerivedScopeFormView {
	public static function render(locals:DerivedScopeFormLocals):HtmlNode {
		return <section>
			<form_with model=${locals.note} url="/scope_notes">
				<text_field name=${ScopeNote.f.title} />
			</form_with>
			<for ${author in locals.authors}>
				<form_with model=${author} url=${"/scope_authors/" + author.id} namespace=${"author_" + author.id}>
					<text_field name=${ScopeAuthor.f.email} />
				</form_with>
			</for>
		</section>;
	}
}
