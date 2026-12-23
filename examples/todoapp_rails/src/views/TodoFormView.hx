package views;

import models.Priority;
import models.Todo;
import rails.action_view.HtmlNode;
import routes.Routes;
import shared.TodoHooks;

typedef TodoFormLocals = {
	var currentUserName:String;
	// The record the form is bound to. `TodosController` passes a blank
	// `Todo.build({})` on a normal page load and the rejected record after a
	// failed create.
	var todo:Todo;
}

// Typed Rails form partial, bound to a record.
//
// Demonstrates: Rails form helpers authored as HHX tags, backed by typed
// model field refs and bound to a model object (`form_with model: todo`).
// Because the form has a record, a failed create re-renders it with the
// submitted values in the inputs and the validation messages in
// `<field_errors>`, as in a hand-written Rails form.
// Type safety: the form takes its param scope from the type of
// `model=${locals.todo}`, so the tag does not repeat `Todo.railsParamKey`.
// `Todo.f.title` and `Todo.f.notes` are generated field refs, so a renamed or
// missing `Todo` field fails in Haxe instead of becoming a broken Rails param.
// The options of the priority select are `Priority` values, so a misspelled
// one does not compile. The controller adds `current_user.id` server-side, so this form
// does not carry spoofable user ids.
// IntelliSense: editors should complete `Todo.f.*`, `Routes.todosPath`, and the
// `currentUserName`/`todo` locals.
// Ruby/Rails output: `form_with model: todo, url: todos_path, scope: :todo`
// and normal form builder calls. `<field_errors>` reads
// `form.object.errors[:title]`.
//
// Try it: put `<text_area name=${User.f.email}>` in this `Todo` form
// -> "Rails form field refs must belong to the same model as the typed
// <form_with> scope". Rails would post it as `todo[email]` and strong params
// would drop it.
//
// Turbo: the form carries the stable id `TodoHooks.todoFormId`, so a
// successful create can replace it with a blank form through a server-rendered
// Turbo Stream.
//
// The title input keeps the browser-side `required` attribute. The server
// still validates: a title of only spaces passes `required`, is trimmed by
// `Todo.normalizeTitle`, and fails `presence`.
@:railsTemplate("todos/_typed_form")
@:railsTemplateAst("render")
class TodoFormView {
	public static function render(locals:TodoFormLocals):HtmlNode {
		return <form_with model=${locals.todo} url=${Routes.todosPath()} local id=${TodoHooks.todoFormId} class=${TodoHooks.formClass}>
			<p class="form-owner-note">New tasks will be assigned to ${locals.currentUserName}.</p>
			<div>
				<field_label name=${Todo.f.title}>What should ship next?</field_label>
				<text_field name=${Todo.f.title} placeholder="Write the HHX form DSL" required />
				<field_errors name=${Todo.f.title} class="field-error" aria-live="polite" />
			</div>
			<div>
				<field_label name=${Todo.f.priority}>How urgent is it?</field_label>
				<select name=${Todo.f.priority} options=${[
					{label: "Normal", value: Priority.Normal.toString()},
					{label: "High", value: Priority.High.toString()},
					{label: "Urgent", value: Priority.Urgent.toString()}
				]} />
				<field_errors name=${Todo.f.priority} class="field-error" />
			</div>
			<div>
				<field_label name=${Todo.f.notes}>Why does it matter?</field_label>
				<text_area name=${Todo.f.notes} placeholder="Add a short implementation note" rows=${3} />
				<field_errors name=${Todo.f.notes} class="field-error" />
			</div>
			<submit type="submit">Add task</submit>
		</form_with>;
	}
}
