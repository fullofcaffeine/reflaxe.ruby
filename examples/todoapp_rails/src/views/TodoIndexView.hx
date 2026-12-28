package views;

import i18n.Texts;
import models.ChatMessage;
import models.Todo;
import models.User;
import rails.action_view.FlashMessages;
import rails.action_view.HtmlNode;
import rails.action_view.Template;
import rails.turbo.StreamName;
import shared.TodoHooks;

@:railsTemplate("todos/index")
class TodoIndexView {
	public static function render(todos:Array<Todo>, chatMessages:Array<ChatMessage>, currentUser:User, formTodo:Todo):HtmlNode {
		return <>
			<content_for name=${TodoHooks.headSlot}>
				<meta name=${TodoHooks.templateMetaName} content=${TodoHooks.templateMetaContent} />
				<meta name="turbo-refresh-method" content="morph" />
				<meta name="turbo-refresh-scroll" content="preserve" />
			</content_for>
			<turbo_stream_from stream=${StreamName.record(currentUser)} />
			<main class=${TodoHooks.shellClass}>
				<partial template=${Template.of(AppTopBarView)} locals=${{currentUser: currentUser}} />
				<if ${FlashMessages.hasMessage()}>
					<div class=${"app-flash is-" + FlashMessages.kind()} role="status" aria-live="polite">
						<span>Session message</span>
						<p>${FlashMessages.message()}</p>
					</div>
				</if>
				<div class=${TodoHooks.flashClass} ${TodoHooks.flashAttr} role="status" aria-live="polite" hidden></div>
				<section class="hero">
					<div class="card">
						<span class="eyebrow">RailsHx sample</span>
						<h1>Typed Rails, polished Ruby.</h1>
						<p class="hero-copy">
							This todo app is authored in Haxe with typed ActiveRecord metadata,
							strong params, route helpers, and a Haxe-owned Rails template artifact.
						</p>
					</div>

					<aside class="card" aria-label="Todo stats">
						<div class="stat">
							<strong>${todos.length}</strong>
							<span>${Texts.board.openTasks({count: todos.length})}</span>
						</div>
						<div class="stat">
							<strong>${Todo.typedColumnCount()}</strong>
							<span>${Texts.board.typedColumns({count: Todo.typedColumnCount()})}</span>
						</div>
					</aside>
				</section>

				<turbo_frame id=${TodoHooks.userFrameId} class=${TodoHooks.userFrameClass}></turbo_frame>

				<section class="workspace">
					<div class="card">
						<h2>${Texts.board.addTask()}</h2>
						<partial template=${Template.of(TodoFormView)} locals=${{currentUserName: currentUser.name, todo: formTodo}} />
					</div>

					<div id=${TodoHooks.openWorkId} class="card open-work-card" tabindex="-1">
						<h2>${Texts.board.openWork()}</h2>
						<partial template=${Template.of(TodoListView)} locals=${{todos: todos}} />
					</div>
				</section>

				<partial template=${Template.of(ChatPanelView)} locals=${{messages: chatMessages}} />

				<partial template=${Template.of(TodoDashboardView)} locals=${{todos: todos}} />
			</main></>;
	}
}
