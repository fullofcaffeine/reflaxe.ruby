package views;

import models.ScopeAuthor;
import rails.action_view.HtmlNode;

typedef StringLabelLocals = {
	var saveLabel:String;
}

// Positive fixture: this file must compile to the exact ERB that the smoke
// test lists.
//
// A label is text. A string literal, a `String` local and a String
// expression are all accepted in the label positions, as `text=...` or as
// child text. A field ref stays valid where a tag takes one (`name=`). The
// negative fixtures `views.RefLabel*View` put a field ref in these label
// positions and must not compile.

@:railsTemplate("scope/_string_label")
@:railsTemplateAst("render")
class StringLabelView {
	public static function render(locals:StringLabelLocals):HtmlNode {
		return <section>
			<link_to text="Authors" url="/scope_authors" />
			<link_to text=${locals.saveLabel} url="/scope_authors" />
			<button_to text="Archive" url="/scope_authors" />
			<form_with url="/scope_authors" scope=${ScopeAuthor.railsParamKey} local>
				<field_label name=${ScopeAuthor.f.email} text="Email" />
				<field_label name=${ScopeAuthor.f.email}>${locals.saveLabel}</field_label>
				<text_field name=${ScopeAuthor.f.email} placeholder="Email" />
				<submit text="Save" />
				<submit text=${locals.saveLabel} />
				<submit>${"Save " + locals.saveLabel}</submit>
			</form_with>
		</section>;
	}
}
