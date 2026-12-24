package views;

import models.Todo;
import rails.action_view.Component as RailsComponent;
import rails.action_view.HtmlNode;
import rails.action_view.Slot;
import rails.action_view.Template;
import routes.Routes;
import shared.TodoHooks;

@:railsTemplate("todos/_dashboard")
class TodoDashboardView {
	public static function render(todos:Array<Todo>):HtmlNode {
		// The second route comes from a Ruby file, `rails/config/routes_rails_owned.rb`.
		return <component component=${RailsComponent.of(TodoCardView, TodoHooks.componentBodySlot)} locals=${{
			eyebrow: "Composed typed component",
			title: "One typed component, reused by Rails.",
			body: Slot.content()
		}}>
			<link_to url=${TodoHooks.openWorkHref} class="typed-route-link" ${TodoHooks.scrollAttr}>
				<span>${todos.length > 0 ? "Jump to open work" : "Jump to the empty state"}</span>
				<span class="typed-route-count">${todos.length}</span>
			</link_to>
			<link_to url=${Routes.legacyHealthPath()} class="typed-route-link rails-owned-route-link">
				<span>Rails-owned route, typed in Haxe</span>
			</link_to>
			<partial template=${Template.of(TodoSummaryView)} locals=${{todos: todos}} />
		</component>;
	}
}
