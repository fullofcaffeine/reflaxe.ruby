package controllers;

import app.auth.UserAuth;
import models.ChatMessage;
import models.Todo;
import rails.action_controller.SendDisposition;
import rails.action_controller.Status;
import rails.action_view.Template;
import rails.macros.ControllerDsl.*;
import rails.turbo.StreamTarget;
import rails.turbo.TurboStreams;
import routes.Routes;
import shared.TodoHooks;
import shared.TodoJson;
import views.TodoFormView;
import views.TodoIndexView;
import views.TodoListView;

// The board of the signed-in user.
//
// Try it: write `titel` for `title` in `permit`. Haxe stops with "Todo has no
// attribute "titel". Did you mean "title"?". Rails drops the param and says nothing.
@:railsController
class TodosController extends ApplicationController {
	static final lifecycle = {
		beforeAction(UserAuth.authenticate);
	};

	// `/todos.json` has the fields of `TodoJson`, and no other column.
	//
	// Try it: write `var titel:String;` in `TodoJson`. Haxe stops with "Todo has
	// no column, association or method "titel". Did you mean "title"?".
	public function index() {
		respondTo(format -> {
			format.html(() -> renderBoard(Todo.build({}), Status.ok));
			format.json(() -> render({json: asJson(Todo.openFor(UserAuth.currentRequired(this).id), TodoJson)}));
		});
	}

	public function create() {
		var user = UserAuth.currentRequired(this);
		var todo = user.todos.build(permit(Todo, [title, priority, notes]));
		if (!todo.save()) {
			// The form shows the rejected values and their errors.
			renderBoard(todo, Status.unprocessableEntity);
			return;
		}
		respondTo(format -> {
			// The new list, and a blank form in place of the submitted one.
			format.turboStream(() -> render({
				turboStream: [
					TurboStreams.replace(StreamTarget.named(TodoHooks.todoListId), Template.of(TodoListView), {
						todos: Todo.openFor(user.id).toArray()
					}),
					TurboStreams.replace(StreamTarget.named(TodoHooks.todoFormId), Template.of(TodoFormView), {
						currentUserName: user.name,
						todo: Todo.build({})
					})
				]
			}));
			format.html(() -> redirectToLocation(Routes.todosPath(), {status: Status.seeOther}));
		});
	}

	public function completed() {
		var user = UserAuth.currentRequired(this);
		var titles = user.todos.where({isCompleted: true}).order(Todo.f.title.asc()).pluck(Todo.f.title);
		render({plain: "Completed todos: " + titles.join(", ")});
	}

	// The todo of another user is not in `user.todos`, so Rails answers 404.
	public function complete() {
		var todo = UserAuth.currentRequired(this).todos.find(params().route("id"));
		todo.update({isCompleted: true});
		flash.notice("Todo completed");
		redirectToLocation(Routes.todosPath(), {status: Status.seeOther});
	}

	public function optionalReport() {
		var count = UserAuth.currentRequired(this).todos.count();
		var year = params().get("year");
		render({plain: "Todo report for " + (year == null ? "all years" : year) + ": " + count + " todos"});
	}

	public function file() {
		sendData("RailsHx file route: " + params().route("path") + "\n", {
			filename: "todoapp-route.txt",
			type: "text/plain",
			disposition: SendDisposition.inlineContent
		});
	}

	function renderBoard(formTodo:Todo, status:Status):Void {
		var user = UserAuth.currentRequired(this);
		renderView(TodoIndexView, {
			todos: Todo.openFor(user.id).toArray(),
			chatMessages: ChatMessage.latest().toArray(),
			currentUser: user,
			formTodo: formTodo
		}, {status: status});
	}
}
