package rails.test;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.macros.TypeNames;
import reflaxe.macros.UserCode;
#end

/**
	Phantom type for compiler-erased Rails request params payloads.

	The Ruby compiler lowers `RequestParams.model(...)` calls directly to a
	Rails params hash. This carrier gives Haxe request options a precise type
	without exposing a raw dynamic hash in app-facing test code.
**/
class RequestParamsPayload<TAttrs> {
	private function new() {}
}

/**
	Typed request-param helpers for Haxe-authored Rails tests.

	`model(Todo.railsParamKey, {...})` is a macro so it can validate object
	keys against the model's `@:railsColumn` and `@:railsExternalAttribute`
	fields (a form posts `password` too) before the Ruby compiler
	lowers the marker to a normal Rails params hash such as
	`{"todo" => {title: "Ship", is_completed: false}}`.
**/
class RequestParams {
	public static macro function model(root:Expr, attrs:Expr):Expr {
		return UserCode.expand(() -> {
			var modelName = sourceRailsModelKey(root);
			if (modelName == null) {
				Context.error("RequestParams.model expects a generated model key such as Todo.railsParamKey.", root.pos);
			}
			// A model name that Haxe does not know: the typing of the root reports it.
			UserCode.typeExpr(root);
			var model = resolveModel(modelName, root.pos);
			validateRequestParamAttrs(model, attrs);
			// The root is the model's own `railsParamKey`, so the posted params use
			// the key that `form_with` and `requirePermit` use (`billing_invoice` for
			// `models.billing.Invoice`). The compiler reads its inlined String value.
			return macro rails.test.RequestParams.modelRoot($root, $attrs);
		});
	}

	public static function modelRoot<TAttrs>(root:String, attrs:TAttrs):RequestParamsPayload<TAttrs> {
		throw "rails.test.RequestParams.modelRoot must be lowered by reflaxe.ruby.";
	}

	#if macro
	static function sourceRailsModelKey(expr:Expr):Null<String> {
		return switch (expr.expr) {
			case EField(owner, "railsParamKey"):
				sourceExprName(owner);
			case EParenthesis(inner) | ECheckType(inner, _):
				sourceRailsModelKey(inner);
			case _:
				null;
		}
	}

	static function sourceExprName(expr:Expr):Null<String> {
		return switch (expr.expr) {
			case EConst(CIdent(name)):
				name;
			case EField(owner, field):
				var prefix = sourceExprName(owner);
				prefix == null ? field : prefix + "." + field;
			case _:
				null;
		}
	}

	static function resolveModel(name:String, pos:Position):ClassType {
		var model = TypeNames.findClass(name);
		if (model == null) {
			Context.error('RequestParams.model expected $name to resolve to a RailsHx model class.', pos);
		}
		return model;
	}

	static function validateRequestParamAttrs(model:ClassType, attrs:Expr):Void {
		var known = writableFieldNames(model);
		switch (attrs.expr) {
			case EObjectDecl(fields):
				for (field in fields) {
					if (!known.exists(field.field)) {
						Context.error('RequestParams.model field "${field.field}" is not a @:railsColumn field on ${model.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("RequestParams.model attrs must be an object literal so RailsHx can validate model fields.", attrs.pos);
		}
	}

	static function writableFieldNames(model:ClassType):Map<String, Bool> {
		var out = new Map<String, Bool>();
		for (field in model.fields.get()) {
			if (field.meta.has(":railsColumn") || field.meta.has(":railsExternalAttribute")) {
				out.set(field.name, true);
			}
		}
		return out;
	}
	#end
}
