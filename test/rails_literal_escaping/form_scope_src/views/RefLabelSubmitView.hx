package views;

import models.ScopeAuthor;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// A field ref is not a label. `ScopeAuthor.f.email` would emit
// `form.submit ScopeAuthor.f.email`, the Haxe path printed as Ruby: a
// `NameError` at render time, because the `f` registry has no Ruby form.
@:railsTemplate("scope/_ref_label_submit")
@:railsTemplateAst("render")
class RefLabelSubmitView {
	public static function render():HtmlNode {
		return <form_with url="/scope_authors" scope=${ScopeAuthor.railsParamKey} local>
			<text_field name=${ScopeAuthor.f.email} />
			<submit text=${ScopeAuthor.f.email} />
		</form_with>;
	}
}
