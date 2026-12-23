package views;

import rails.action_view.HtmlNode;

typedef PageLocals = {
	var name:String;
	var ?note:String;
}

@:railsTemplate("pages/show")
@:railsTemplateAst("render")
class PageView {
	public static function render(locals:PageLocals):HtmlNode {
		return <p>${locals.name}</p>;
	}
}

@:railsTemplate("pages/empty")
@:railsTemplateAst("render")
class EmptyView {
	public static function render():HtmlNode {
		return <p>empty</p>;
	}
}

@:railsTemplate("layouts/page")
@:railsTemplateAst("render")
class PageLayout {
	public static function render(locals:{title:String}):HtmlNode {
		return <main title=${locals.title}><rails_yield /></main>;
	}
}
