package views;

import rails.action_view.HtmlNode;

typedef CardLocals = {
	var eyebrow:String;
	var title:String;
}

@:railsTemplate("cards/_card")
@:railsTemplateAst("render")
class CardView {
	public static function render(locals:CardLocals):HtmlNode {
		return <section>
			<span class="eyebrow">${locals.eyebrow}</span>
			<h2>${locals.title}</h2>
		</section>;
	}
}
