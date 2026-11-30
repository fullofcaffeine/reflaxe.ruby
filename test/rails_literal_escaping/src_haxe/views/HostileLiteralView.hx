package views;

import rails.action_view.HtmlNode;

typedef HostileLiteralLocals = {
	var name:String;
}

// Hostile literals in an HHX template.
//
// Each literal below must reach the browser as plain text:
// - Ruby interpolation (`#{...}`, `#@ivar`, `#$global`) and backticks must not
//   run inside the `<%= "..." %>` tag that carries a Haxe string expression.
// - `%>` inside a Ruby literal must not end the ERB tag early.
// - A constant attribute value must not close its attribute, open a tag, or
//   start an ERB tag.
// - `<%` written as static markup text must not start an ERB tag.
// The smoke test renders this template with Erubi and stdlib ERB and compares
// the text against the same values.

@:railsTemplate("hostile/_literals")
@:railsTemplateAst("render")
class HostileLiteralView {
	public static final INTERPOLATION = "sum #{6 * 7} shell #{`echo PWNED`} ivar #@secret global #$0";
	public static final ERB_CLOSE = "erb <%= 6 * 7 %> tail %> -%> done";
	public static final ATTRIBUTE = 'say "hi" <b> & <%= 6 * 7 %> it\'s';
	public static final CONTROL = "line one\nline two\ttabbed \\ backslash";

	public static function render(locals:HostileLiteralLocals):HtmlNode {
		return <section id="hostile" title=${ATTRIBUTE} data-interp=${INTERPOLATION} data-markup="Tom &amp; Jerry &quot;q&quot; a>b & c">
			<p id="interpolation">${INTERPOLATION}</p>
			<p id="erb-close">${ERB_CLOSE}</p>
			<p id="control">${CONTROL}</p>
			<p id="concat">${"hello " + locals.name + " #{6 * 7} %>"}</p>
			<p id="inline">${"<%= 6 * 7 %>"}</p>
			<p id="static-text">static #{6 * 7} %> -%> text</p>
			<link_to text=${INTERPOLATION} url="/hostile" title=${ERB_CLOSE} />
			<turbo_frame id=${ATTRIBUTE}>frame</turbo_frame>
		</section>;
	}
}
