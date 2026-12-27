package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import rails.macros.RailsDiagnosticCodes;

/**
	Model that a typed `<form_with scope=...>` binds its field tags to.

	`path` is the dotted Haxe class path. It identifies the model and appears
	in diagnostics.
**/
typedef RailsFormScopeModel = {
	path:String,

	/**
		True inside `<fields_for>`. A wrong ref of a nullable column is an error
		there. In `<form_with>` it is a warning, because an app of an earlier
		release can depend on it.
	**/
	?isNested:Bool,

	/** Reports an input for `_destroy` that Rails ignores. Null when there is nothing to check. **/
	?checkDestroy:Null<(pos:Position) -> Void>
}

/**
	Fail-closed rule for field refs inside a model-scoped `<form_with>`.

	A Rails form builder posts every field under the form scope:
	`form_with scope: :todo` plus `form.text_area :email` posts `todo[email]`.
	A field ref of another model (`User.f.email`) therefore names a column
	that the scope model does not have, and strong params drop or reject it
	at runtime. `ParamsMacro.requirePermit` rejects that mismatch on the
	controller side; this service applies the same rule on the view side.

	A ref of a nullable column (`User.f.nickname`) had no check in the 1.x
	releases. The controller can read such a parameter by hand, so the mistake is
	warning RHX2057, and `-D reflaxe_ruby_strict_form_fields` makes it an error.

	The rule needs both ends to be typed:

	- The scope must be a `rails.active_record.ModelKey<TModel>` value, such
	  as the generated `Todo.railsParamKey`. A string literal scope
	  (`scope="user"`) carries no model, so its fields are not checked. That
	  keeps Rails-owned and Devise forms (`scope="user"` with
	  `DeviseFormFields.email`) working.
	- The field name must be a model-owned ref: `Field<TModel, TValue>` or
	  `NullableField<TModel, TValue>`
	  (`Todo.f.title`, `Todo.fields.title`, `Todo.titleField`), an Active
	  Storage `One<TModel>`/`Many<TModel>` attachment ref, or the association
	  ref of a `<field_errors>` tag (`Todo.a.user`). A string literal
	  name or a plain `@:railsField` String marker carries no model and is
	  accepted in any form.

	Models are compared by exact class path. `ModelMacro` does not support a
	model that extends another model, so there is no inherited-column case.

	The service only reports errors. It never changes the emitted ERB.
**/
class RailsFormScopePolicy {
	/** Makes RHX2057 an error. **/
	static inline final STRICT_DEFINE = "reflaxe_ruby_strict_form_fields";

	static inline final NULLABLE_FIELD = "rails.active_record.NullableField";

	/**
		Model of a typed form scope expression, or null when the scope carries
		no model (string literal, plain String constant).
	**/
	public static function scopeModel(scopeExpr:TypedExpr):Null<RailsFormScopeModel> {
		return ownerModel(scopeExpr, isModelKey);
	}

	/**
		Reports a field ref that belongs to another model than the form scope.

		`fieldName` is the Rails field name that the caller already resolved.
		It only appears in the diagnostic.
	**/
	public static function checkFieldRef(formModel:Null<RailsFormScopeModel>, nameExpr:TypedExpr, fieldName:String):Void {
		if (formModel == null) {
			return;
		}
		if (fieldName == "_destroy" && formModel.checkDestroy != null) {
			formModel.checkDestroy(nameExpr.pos);
		}
		var fieldModel = ownerModel(nameExpr, isModelFieldRef);
		if (fieldModel == null || fieldModel.path == formModel.path) {
			return;
		}
		var message = 'Rails form field refs must belong to the same model as the typed <form_with> scope: "'
			+ fieldName
			+ '" is a '
			+ fieldModel.path
			+ " field ref, but the form is scoped to "
			+ formModel.path
			+ ", so Rails would post it as a "
			+ formModel.path
			+ " attribute. Use a "
			+ shortName(formModel)
			+ " field ref such as "
			+ shortName(formModel)
			+ ".f.<field>, or move this field into a form scoped to "
			+ shortName(fieldModel)
			+ ".railsParamKey.";
		if (formModel.isNested == true || ownerModel(nameExpr, path -> path == NULLABLE_FIELD) == null) {
			Context.error(message, nameExpr.pos);
		}
		message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.FORM_FIELD_MODEL) + message;
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, nameExpr.pos);
		}
		Context.warning(message + " Define " + STRICT_DEFINE + " to make this an error.", nameExpr.pos);
	}

	/**
		Finds the model type parameter of a typed ref.

		`HtmlNode.FormWith` and the field constructors take `String`, so the
		typer wraps a `ModelKey<T>` or `Field<T, V>` argument in an implicit
		cast (the abstracts declare `to String`). An `inline` ref such as
		`Todo.railsParamKey` is also replaced by its `named("todo")` value.
		The abstract type survives on one of the wrapped expressions, so this
		walks inward through casts, metadata and parentheses and reads the
		first type that `accepts` recognizes.
	**/
	static function ownerModel(expr:TypedExpr, accepts:(abstractPath:String) -> Bool):Null<RailsFormScopeModel> {
		var model = modelParam(expr.t, accepts);
		if (model != null) {
			return model;
		}
		return switch (expr.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, _): ownerModel(inner, accepts);
			case _: null;
		}
	}

	static function modelParam(type:Type, accepts:(abstractPath:String) -> Bool):Null<RailsFormScopeModel> {
		return switch (type) {
			case TAbstract(abstractRef, params) if (params.length > 0 && accepts(abstractRef.toString())):
				// An unbound type parameter (`ModelKey.named("todo")` with no
				// expected type) follows to a monomorph, not a class: no model.
				switch (Context.follow(params[0])) {
					case TInst(classRef, _): {path: classRef.toString()};
					case _: null;
				}
			case TLazy(lazy): modelParam(lazy(), accepts);
			case _: null;
		}
	}

	static function isModelKey(abstractPath:String):Bool {
		return abstractPath == "rails.active_record.ModelKey";
	}

	static function isModelFieldRef(abstractPath:String):Bool {
		return abstractPath == "rails.active_record.Field"
			|| abstractPath == NULLABLE_FIELD
			|| abstractPath == "rails.active_record.Association"
			|| abstractPath == "rails.active_storage.One"
			|| abstractPath == "rails.active_storage.Many";
	}

	static function shortName(model:RailsFormScopeModel):String {
		return model.path.substr(model.path.lastIndexOf(".") + 1);
	}
}
#end
