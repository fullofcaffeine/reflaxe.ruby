import rails.action_view.HtmlNode;

typedef CardLocals = {
	var title:String;
}

@:railsTemplate("cards/card")
class CardView {
	public static function render(locals:CardLocals):HtmlNode {
		return <b>${locals.title}</b>;
	}
}

// The page gets no class and no text of these tags.

@:railsTemplate("cards/index")
class IndexView {
	public static function render():HtmlNode {
		// @formatter:off
		return <>
			<partial template=${CardView} locals=${{title: "One"}} class="wide" />
		</>;
		// @formatter:on
	}
}

class Main {
	static function main() {}
}
