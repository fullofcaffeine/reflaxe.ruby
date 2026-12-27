package views;

import models.Todo;
import rails.action_view.HtmlNode;
import shared.TodoHooks;

@:railsTemplate("todos/_list")
class TodoListView {
	public static function render(todos:Array<Todo>):HtmlNode {
		return <div id=${TodoHooks.todoListId} class="todo-list-frame">
			<if ${todos.length > 0}>
				<ul class=${TodoHooks.listClass}>
					<for ${todo in todos}>
						<li class=${TodoHooks.itemClass}>
							<span class=${TodoHooks.dotClass} aria-hidden="true"></span>
							<div>
								<span>${todo.title}</span>
								<if ${todo.priority != Normal}>
									<span class=${"priority-pill is-" + todo.priority.toString()}>${todo.priorityLabel()}</span>
								</if>
								<if ${todo.notes != ""}>
									<p class="todo-notes">${todo.notes}</p>
								</if>
							</div>
						</li>
					</for>
				</ul>
			<else>
				<div class="empty-state">
					No open tasks. Serene, but suspicious.
				</div>
			</if>
		</div>;
	}
}
