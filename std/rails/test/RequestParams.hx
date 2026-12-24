package rails.test;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.TypeNames;
import reflaxe.macros.UserCode;

using haxe.macro.TypeTools;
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

	New tests use the shorter `rails.test.Request.params(Todo, {...})`, which also
	checks the type of each value.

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
	/** The expansion of `rails.test.Request.params`. **/
	public static function modelParams(model:Expr, attributes:Null<Expr>):Expr {
		var unfinished = EditorRequest.unfinishedCall(attributes, "attributes:Expr", [model]);
		if (unfinished != null) {
			return unfinished;
		}
		return UserCode.expand(() -> {
			var type = switch (UserCode.typeExpr(model).expr) {
				case TTypeExpr(TClassDecl(ref)): ref.get();
				case _: Context.error("params expects a model class, for example params(Todo, {title: \"Ship\"}).", model.pos);
			}
			if (EditorRequest.atCursor(attributes)) {
				var names = EditorRequest.unfinishedObject(type.fields.get().filter(isWritable));
				return macro @:pos(attributes.pos) ($attributes : $names);
			}
			var fields = switch (attributes.expr) {
				case EObjectDecl(fields): fields;
				case EBlock([]): [];
				case _: Context.error("params attributes must be an object literal, for example params(Todo, {title: \"Ship\"}).", attributes.pos);
			}
			var checked:Array<ObjectField> = [
				for (field in fields)
					{field: field.field, quotes: field.quotes, expr: formValue(type, field)}
			];
			var literal:Expr = {expr: EObjectDecl(checked), pos: attributes.pos};
			return macro @:pos(model.pos) rails.test.RequestParams.modelRoot($model.railsParamKey, $literal);
		});
	}

	/** The value of `field`, typed as its column. Text is also correct: a form sends each value as text. **/
	static function formValue(model:ClassType, field:ObjectField):Expr {
		var column = Lambda.find(model.fields.get(), column -> column.name == field.field && isWritable(column));
		if (column == null) {
			Context.error("params field \"" + field.field + "\" is not a column or an external attribute of " + model.name + ".", field.expr.pos);
		}
		var isText = switch (try Context.follow(Context.typeof(field.expr)) catch (_:haxe.macro.Expr.Error) null) {
			case TInst(_.get() => {pack: [], name: "String"}, _): true;
			case _: false;
		}
		if (isText) {
			return field.expr;
		}
		var expected = column.type.toComplexType();
		return macro @:pos(field.expr.pos) ($e{field.expr} : $expected);
	}

	static function isWritable(field:ClassField):Bool {
		return field.meta.has(":railsColumn") || field.meta.has(":railsExternalAttribute");
	}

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
			if (isWritable(field)) {
				out.set(field.name, true);
			}
		}
		return out;
	}
	#end
}
