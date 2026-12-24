package views;

import models.Priority;
import models.Todo;
import rails.action_view.HtmlNode;
import routes.Routes;
import shared.TodoHooks;

// Try it: put `<text_area name=${User.f.email}>` in this form. Haxe stops with
// "Rails form field refs must belong to the same model as the typed <form_with>
// scope". Rails posts `todo[email]`, and strong params drop it.
@:railsTemplate("todos/_typed_form")
class TodoFormView {
	public static function render(currentUserName:String, todo:Todo):HtmlNode {
		return <form_with model=${todo} url=${Routes.todosPath()} local id=${TodoHooks.todoFormId} class=${TodoHooks.formClass}>
			<p class="form-owner-note">New tasks will be assigned to ${currentUserName}.</p>
			<div>
				<field_label name=${Todo.f.title}>What should ship next?</field_label>
				<text_field name=${Todo.f.title} id=${TodoHooks.todoTitleId} placeholder="Write the HHX form DSL" required />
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
