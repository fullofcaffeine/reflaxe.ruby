package views;

import rails.action_view.Component as RailsComponent;
import rails.action_view.HtmlNode;
import rails.action_view.Slot;

typedef PageLocals = {
	var name:String;
}

typedef CardLocals = {
	var title:String;
	var body:Slot;
}

// RHX2009: the card does not declare `note`.

@:railsTemplate("pages/show")
@:railsTemplateAst("render")
class PageView {
	public static function render(locals:PageLocals):HtmlNode {
		return <component component=${RailsComponent.of(CardView, "body")} locals=${{note: 1, title: locals.name, body: Slot.content()}}>
			<p>text</p>
		</component>;
	}
}

@:railsTemplate("components/_card")
@:railsTemplateAst("render")
class CardView {
	public static function render(locals:CardLocals):HtmlNode {
		return <div title=${locals.title}>${locals.body}</div>;
	}
}
