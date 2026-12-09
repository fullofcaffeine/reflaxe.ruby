package controllers;

import app.auth.UserAuth;
import models.ChatMessage;
import models.Todo;
import models.User;
import rails.action_controller.SendDisposition;
import rails.action_view.Template;
import rails.action_controller.Status;
import rails.macros.ControllerDsl.beforeAction;
import rails.macros.ParamsMacro;
import rails.macros.ViewMacro;
import rails.turbo.StreamTarget;
import rails.turbo.TurboStreams;
import routes.Routes;
import shared.TodoHooks;
import views.ApplicationLayoutView;
import views.TodoFormView;
import views.TodoFormView.TodoFormLocals;
import views.TodoIndexView;
import views.TodoListView;
import views.TodoListView.TodoListLocals;

typedef TodoIndexLocals = {
	var todos:Array<Todo>;
	var chatMessages:Array<ChatMessage>;
	var todoCount:Int;
	var typedColumnCount:Int;
	var currentUser:User;
	// The record behind the "add task" form: a blank `Todo` on a normal page
	// load, or the rejected one (with its values and errors) after a failed
	// create.
	var formTodo:Todo;
}

// RailsHx todo controller.
//
// Demonstrates: typed ActiveRecord queries, typed route helpers, typed strong
// params, and typed template rendering in one Rails controller.
// Type safety: `Todo.openFor(...)` and `Todo.f.title` come from the model;
// `Template.of(TodoIndexView) : Template<TodoIndexLocals>` checks render
// locals; `ParamsMacro.requirePermit` derives permitted fields from model refs.
// IntelliSense: editors should complete model refs, relation chains,
// `Routes.todosPath`, locals fields, and controller helper methods.
// Ruby/Rails output: a normal Rails controller using ActiveRecord, strong
// params, route helpers, and `render`/`redirect_to`.

@:railsController
class TodosController extends ApplicationController {
	static final lifecycle = {
		// The board is a real authenticated Rails surface. Devise owns the
		// redirect/filter; RailsHx only gives the filter a typed Haxe ref.
		beforeAction(UserAuth.authenticate);
	};

	// `Todo.build({})` is the blank record behind the "add task" form
	// (`Todo.new` in the generated Ruby).
	public function index() {
		renderBoard(UserAuth.currentRequired(this), Todo.build({}));
	}

	// Try it: change the permit list to `[Todo.f.title, User.f.email]` and
	// recompile. Haxe fails with "requirePermit field refs must belong to the
	// same model as the typed params root". In plain Rails a wrong permit key is
	// a silently dropped param.
	public function create() {
		var currentUser = UserAuth.currentRequired(this);
		var attrs = ParamsMacro.requirePermit(this.params(), Todo.railsParamKey, [Todo.f.title, Todo.f.notes]);
		attrs = ParamsMacro.mergeField(attrs, Todo.f.userId, currentUser.id);
		// Classic Rails create: build, `save`, and branch on the Bool result.
		// `save():Bool` is the typed way to tell failure from success, so the
		// result cannot be ignored by accident the way `Todo.create(attrs)` was.
		var todo = Todo.build(attrs);
		if (!todo.save()) {
			// Re-render the board with the rejected record and 422. The form is
			// bound to `formTodo`, so Rails refills the inputs and
			// `<field_errors>` prints the validation messages. Turbo replaces the
			// page from a 422 form response by itself: no client code is needed.
			renderBoardUnprocessable(currentUser, todo);
			return;
		}
		respondTo(function(format) {
			format.turboStream(function() {
				// Two server-rendered streams, as in a hand-written Hotwire app:
				// the refreshed list, and a blank form in place of the submitted
				// one (which also removes error messages from an earlier attempt).
				render({
					turboStream: [
						TurboStreams.replace(StreamTarget.named(TodoHooks.todoListId), (Template.of(TodoListView) : Template<TodoListLocals>), {
							todos: Todo.openFor(currentUser.id).toArray()
						}),
						TurboStreams.replace(StreamTarget.named(TodoHooks.todoFormId), (Template.of(TodoFormView) : Template<TodoFormLocals>), {
							currentUserName: currentUser.name,
							todo: Todo.build({})
						})
					]
				});
			});
			format.html(function() {
				redirectToLocation(Routes.todosPath(), {status: Status.seeOther});
			});
		});
	}

	public function completed() {
		var currentUser = UserAuth.currentRequired(this);
		var titles = Todo.where({isCompleted: true, userId: currentUser.id}).order(Todo.f.title.asc()).pluck(Todo.f.title);
		render({plain: "Completed todos: " + titles.join(", "), status: Status.ok});
	}

	public function complete() {
		var currentUser = UserAuth.currentRequired(this);
		var todo = Todo.where({id: paramId(), userId: currentUser.id}).first();
		if (todo == null) {
			render({plain: "Todo not found", status: Status.notFound});
			return;
		}
		todo.update({isCompleted: true});
		this.flash.notice("Todo completed");
		redirectToLocation(Routes.todosPath(), {status: Status.seeOther});
	}

	public function optionalReport() {
		var currentUser = UserAuth.currentRequired(this);
		var year = this.params().get("year");
		var label = year == null ? "all years" : year;
		var count = Todo.where({userId: currentUser.id}).count();
		render({plain: "Todo report for " + label + ": " + Std.string(count) + " todos", status: Status.ok});
	}

	public function file() {
		var path = this.params().get("path");
		var label = path == null ? "root" : path;
		sendData("RailsHx file route: " + label + "\n", {
			filename: "todoapp-route.txt",
			type: "text/plain",
			disposition: SendDisposition.inlineContent,
			status: Status.ok
		});
	}

	// The board render used by `index`. `formTodo` is the record behind the
	// "add task" form.
	//
	// Try it: delete the `todoCount:` line below and recompile. Haxe fails with
	// "renderTemplate locals do not match the Template<TLocals> contract".
	// In plain Rails the view raises `undefined local variable` at request time.
	function renderBoard(currentUser:User, formTodo:Todo):Void {
		var todos = Todo.openFor(currentUser.id).toArray();
		var chatMessages = ChatMessage.latest().toArray();
		ViewMacro.renderTemplateWithLayout(this, (Template.of(TodoIndexView) : Template<TodoIndexLocals>), {
			todos: todos,
			chatMessages: chatMessages,
			todoCount: todos.length,
			typedColumnCount: Todo.typedColumnCount(),
			currentUser: currentUser,
			formTodo: formTodo
		}, Template.layout(ApplicationLayoutView));
	}

	// The same board with `status: :unprocessable_entity`, for a failed create.
	// Known limit: the status is a literal in each render call. A `Status`
	// passed through a method parameter reaches Rails as a String, not a
	// Symbol, so one method with a `status` parameter is not used here.
	function renderBoardUnprocessable(currentUser:User, formTodo:Todo):Void {
		var todos = Todo.openFor(currentUser.id).toArray();
		var chatMessages = ChatMessage.latest().toArray();
		ViewMacro.renderTemplateWithLayoutStatus(this, (Template.of(TodoIndexView) : Template<TodoIndexLocals>), {
			todos: todos,
			chatMessages: chatMessages,
			todoCount: todos.length,
			typedColumnCount: Todo.typedColumnCount(),
			currentUser: currentUser,
			formTodo: formTodo
		}, Template.layout(ApplicationLayoutView), Status.unprocessableEntity);
	}

	function paramId():Int {
		var raw = this.params().get("id");
		var parsed = raw == null ? null : Std.parseInt(raw);
		return parsed == null ? 0 : parsed;
	}
}
