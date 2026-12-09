package views;

import models.ScopeAuthor;
import rails.action_view.HtmlNode;

// Negative fixture: this file must NOT compile.
//
// `name=` reads the field ref. Every other attribute value is printed, so
// `placeholder=` would emit `placeholder: ScopeAuthor.f.email`.
@:railsTemplate("scope/_ref_printed_attribute")
@:railsTemplateAst("render")
class RefPrintedAttributeView {
	public static function render():HtmlNode {
		return <form_with url="/scope_authors" scope=${ScopeAuthor.railsParamKey} local>
			<text_field name=${ScopeAuthor.f.email} placeholder=${ScopeAuthor.f.email} />
		</form_with>;
	}
}
