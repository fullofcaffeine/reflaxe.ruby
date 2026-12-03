package views;

import rails.action_view.H;
import rails.action_view.HtmlNode;

typedef TemplateExpressionLocals = {
	var noteId:Int;
	var noteSlug:String;
	var archived:Bool;
	var ratio:Float;
	var missing:Null<String>;
}

// Value expressions that ERB prints from a `${...}` interpolation.
//
// - A Haxe String `+` converts every operand to text. Ruby `String#+` raises
//   TypeError for an Integer, `true`, or nil, so the compiler emits one Ruby
//   interpolated string (`"/hostile/#{note_id}"`) for the whole chain.
// - Literal text next to an interpolated value stays inert: the `#{...}`,
//   `#@ivar`, and `%>` below must reach the browser as plain characters.
// - `${H.javascriptTag(...)}` as a direct child is compile-time markup. It
//   lowers to the same Rails helper call as the `<javascript_tag>` tag.
// The smoke test renders this template and compares each value with the text
// that Haxe gives for the same expression.

@:railsTemplate("hostile/_expressions")
@:railsTemplateAst("render")
class TemplateExpressionView {
	public static function render(locals:TemplateExpressionLocals):HtmlNode {
		return <section id="expressions">
			<a id="int-href" href=${"/hostile/" + locals.noteId}>Note</a>
			<a id="mixed-href" href=${"/hostile/" + locals.noteId + "/edit?archived=" + locals.archived + "&slug=" + locals.noteSlug}>Edit</a>
			<p id="count">${(locals.noteId + 1) + " notes"}</p>
			<p id="trailing">${locals.noteSlug + "-" + locals.noteId}</p>
			<p id="inert" title=${"#" + "{`id`} #@secret %> " + locals.noteId + "#{`id`}"}>Inert</p>
			<p id="missing">${"missing:" + locals.missing}</p>
			<p id="ratio">${"ratio " + locals.ratio}</p>
			${H.javascriptTag("window.railshxHelper = 3;", [])}
		</section>;
	}
}
