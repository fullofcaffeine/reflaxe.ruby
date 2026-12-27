package views;

import rails.action_view.HtmlNode;
import rails.action_view.Slot;

@:railsTemplate("todos/_card")
class TodoCardView {
	public static function render(eyebrow:String, title:String, body:Slot):HtmlNode {
		return <section class="card typed-dashboard">
			<div class="typed-dashboard-header">
				<span class="eyebrow">${eyebrow}</span>
				<h2>${title}</h2>
			</div>
			${body}
		</section>;
	}
}
