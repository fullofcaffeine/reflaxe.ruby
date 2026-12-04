package views;

import models.ScopeAuthor;
import models.ScopeNote;
import rails.action_view.HtmlNode;

// Positive fixture: this file must compile, and the ERB must not change.
//
// The first form has a typed scope (`ScopeNote.railsParamKey`), so every
// field ref in it must be a `ScopeNote` ref. Column refs (`f`, `fields`,
// `<name>Field`), an attachment ref and a string literal name are accepted.
//
// The other forms show the documented limits of the rule. A string literal
// scope carries no model, so `scope="scope_author"` accepts any field ref,
// also when the form is nested in a typed form.
@:railsTemplate("scope/_same_model_form")
@:railsTemplateAst("render")
class SameModelFormView {
	public static function render():HtmlNode {
		return <section>
			<form_with url="/scope_notes" scope=${ScopeNote.railsParamKey} local multipart>
				<hidden_field name=${ScopeNote.f.id} value="1" />
				<field_label name=${ScopeNote.f.title}>Title</field_label>
				<text_field name=${ScopeNote.f.title} />
				<search_field name=${ScopeNote.fields.title} />
				<email_field name=${ScopeNote.titleField} />
				<password_field name=${ScopeNote.f.title} />
				<text_area name=${ScopeNote.f.body} />
				<check_box name=${ScopeNote.f.pinned} />
				<select name=${ScopeNote.f.title} options=${[{label: "Draft", value: "draft"}]} />
				<file_field name=${ScopeNote.attachments.cover} />
				<div><field_errors name=${ScopeNote.f.title} class="error" /></div>
				<text_field name="untyped_extra" />
				<form_with url="/scope_authors" scope="scope_author" local>
					<text_field name=${ScopeAuthor.f.email} />
				</form_with>
				<submit text="Save" />
			</form_with>
			<form_with url="/scope_authors" scope="scope_author" local>
				<text_field name=${ScopeAuthor.f.email} />
				<text_area name=${ScopeNote.f.body} />
			</form_with>
		</section>;
	}
}
