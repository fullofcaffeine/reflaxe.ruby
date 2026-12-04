package views;

import rails.action_view.HtmlNode;

typedef UnsafeSinkHrefHostPrefixLocals = {
	var suffix:String;
}

// Negative fixture: this file must NOT compile.
//
// The literal starts a host and does not end it, so the value finishes the
// host name: `.evil.example` gives `//cdn.example.evil.example`. A literal
// that ends the host, such as `"//cdn.example/" + suffix`, is accepted.

@:railsTemplate("invalid/_unsafe_sink_href_host_prefix")
@:railsTemplateAst("render")
class UnsafeSinkHrefHostPrefixView {
	public static function render(locals:UnsafeSinkHrefHostPrefixLocals):HtmlNode {
		return <a href=${"//cdn.example" + locals.suffix}>Asset</a>;
	}
}
