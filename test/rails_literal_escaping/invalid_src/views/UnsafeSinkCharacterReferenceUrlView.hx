package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkCharacterReferenceUrlLocals = {}

// Negative fixture: this file must NOT compile.
//
// Character references stay live in an attribute written as HHX markup, so
// `&#106;avascript:` is a `javascript:` URL that a plain text check would
// miss. The compiler rejects a reference in the scheme position.

@:railsTemplate("invalid/_unsafe_sink_character_reference_url")
@:railsTemplateAst("render")
class UnsafeSinkCharacterReferenceUrlView {
	public static function render(locals:UnsafeSinkCharacterReferenceUrlLocals):HtmlNode {
		return <a href="&#106;avascript:alert(1)">Run</a>;
	}
}
