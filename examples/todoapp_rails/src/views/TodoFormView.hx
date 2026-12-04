package views;

import models.Todo;
import rails.action_view.HtmlNode;
import routes.Routes;
import shared.TodoHooks;

typedef TodoFormLocals = {
	var currentUserName:String;
}

// Typed Rails form partial.
//
// Demonstrates: Rails form helpers authored as HHX tags and backed by typed
// model field refs.
// Type safety: `Todo.railsParamKey` supplies the form scope; `Todo.f.title` and
// `Todo.f.notes` are generated field refs, so a renamed or missing `Todo` field
// fails in Haxe instead of becoming a broken Rails param. The controller adds
// `current_user.id` server-side, so this form does not carry spoofable user ids.
// IntelliSense: editors should complete `Todo.f.*`, `Routes.todosPath`, and the
// `currentUserName` local.
// Ruby/Rails output: normal Rails form builder ERB with Rails param names.
//
// Known limits:
// - A field ref from another model is not rejected here. `<text_area
//   name=${User.f.email}>` inside this `Todo`-scoped form compiles and emits
//   `form.text_area :email` (bead `haxe_ruby-fj0j.32`). The controller side is
//   checked: `ParamsMacro.requirePermit` rejects a cross-model field ref.
// - `<field_errors>` reads `form.object.errors`. This form has a scope but no
//   model object, and `TodosController.create` does not re-render it, so the
//   two tags below emit nothing today. They are kept as the place where a
//   re-render with errors will show them.
@:railsTemplate("todos/_typed_form")
@:railsTemplateAst("render")
class TodoFormView {
	public static function render(locals:TodoFormLocals):HtmlNode {
		return <form_with url=${Routes.todosPath()} scope=${Todo.railsParamKey} local class=${TodoHooks.formClass}>
			<p class="form-owner-note">New tasks will be assigned to ${locals.currentUserName}.</p>
			<div>
				<field_label name=${Todo.f.title}>What should ship next?</field_label>
				<text_field name=${Todo.f.title} placeholder="Write the HHX form DSL" required />
				<field_errors name=${Todo.f.title} class="field-error" aria-live="polite" />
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
