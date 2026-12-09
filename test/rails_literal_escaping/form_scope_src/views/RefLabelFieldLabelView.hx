package views;

import models.ScopeAuthor;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// `name=` takes the field ref and emits `:email`. `text=` is the label, and
// a field ref there would emit `form.label :email, ScopeAuthor.f.email`.
@:railsTemplate("scope/_ref_label_field_label")
@:railsTemplateAst("render")
class RefLabelFieldLabelView {
	public static function render():HtmlNode {
		return <form_with url="/scope_authors" scope=${ScopeAuthor.railsParamKey} local>
			<field_label name=${ScopeAuthor.f.email} text=${ScopeAuthor.f.email} />
		</form_with>;
	}
}
