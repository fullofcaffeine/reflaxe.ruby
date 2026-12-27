import rails.action_view.HtmlNode;
import rails.action_view.Slot;

@:railsTemplate("todos/bad_slot")
@:railsTemplateAst("render")
class BadTypedSlotView {
	public static function render():HtmlNode {
		return <div>${Slot.content()}</div>;
	}
}

class Main {
	static function main() {}
}
