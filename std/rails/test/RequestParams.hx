package rails.test;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import rails.macros.NestedAttributes;
import rails.macros.QueryRefs;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.TypeNames;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyNameSuggestions;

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

	/** Only for the expansion of `params`: the attributes of one record of an association. **/
	public static function nested<TAttrs>(attrs:TAttrs):RequestParamsPayload<Void> {
		throw "rails.test.RequestParams.nested must be lowered by reflaxe.ruby.";
	}

	/** Only for the expansion of `params`: the attributes of a `hasMany` association, as `{"0" => {...}, "1" => {...}}`. **/
	public static function nestedList(rows:Array<RequestParamsPayload<Void>>):RequestParamsPayload<Void> {
		throw "rails.test.RequestParams.nestedList must be lowered by reflaxe.ruby.";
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
				return unfinishedAttributes(type, attributes, false);
			}
			var literal = attributesOf(type, attributes, false);
			return macro @:pos(model.pos) rails.test.RequestParams.modelRoot($model.railsParamKey, $literal);
		});
	}

	/**
		The checked attributes of `model`. `nested` is true for the attributes of
		an association, where Rails also reads `id` and `_destroy`.
	**/
	static function attributesOf(model:ClassType, attributes:Expr, nested:Bool):Expr {
		var fields = switch (attributes.expr) {
			case EObjectDecl(fields): fields;
			case EBlock([]): [];
			case EDisplay(_, _) if (nested):
				return unfinishedAttributes(model, attributes, true);
			case _: Context.error("params attributes must be an object literal, for example params(Todo, {title: \"Ship\"}).", attributes.pos);
		}
		var checked:Array<ObjectField> = [
			for (field in fields)
				{
					field: field.field,
					quotes: field.quotes,
					expr: switch (field.field) {
						case "_destroy" if (nested): textOr(field.expr, macro :Bool);
						case "id" if (nested): textOr(field.expr, macro :Int);
						case _: formValue(model, field);
					}
				}
		];
		return {expr: EObjectDecl(checked), pos: attributes.pos};
	}

	/** The literal at the cursor of an editor, with the names that can come next: the columns, and `cardsAttributes` for each association. **/
	static function unfinishedAttributes(model:ClassType, attributes:Expr, nested:Bool):Expr {
		var associations:Array<UnfinishedName> = [
			for (field in model.fields.get()) {
				var target = QueryRefs.associationModel(field);
				if (target == null) {
					continue;
				}
				var row = attributeNames(target, true, []);
				{name: field.name + NESTED_SUFFIX, type: field.meta.has(":hasMany") ? macro :Array<$row> : row, pos: field.pos};
			}
		];
		var names = attributeNames(model, nested, associations);
		return macro @:pos(attributes.pos) ($attributes : $names);
	}

	static function attributeNames(model:ClassType, nested:Bool, more:Array<UnfinishedName>):ComplexType {
		var columns:Array<UnfinishedName> = [
			for (field in model.fields.get())
				if (isWritable(field)) {name: field.name, type: Context.toComplexType(field.type), pos: field.pos}
		];
		var own:Array<UnfinishedName> = nested ? [
			for (name => type in ["id" => macro :Int, "_destroy" => macro :Bool])
				if (!Lambda.exists(columns, column -> column.name == name)) {name: name, type: type, pos: model.pos}
		] : [];
		return EditorRequest.unfinishedNames(columns.concat(own).concat(more));
	}

	/** The value of `field`, typed as its column. Text is also correct: a form sends each value as text. **/
	static function formValue(model:ClassType, field:ObjectField):Expr {
		var column = Lambda.find(model.fields.get(), column -> column.name == field.field && isWritable(column));
		return column != null ? textOr(field.expr, column.type.toComplexType()) : nestedAttributes(model, field);
	}

	static function textOr(value:Expr, expected:ComplexType):Expr {
		var isText = switch (try Context.follow(Context.typeof(value)) catch (_:haxe.macro.Expr.Error) null) {
			case TInst(_.get() => {pack: [], name: "String"}, _): true;
			case _: false;
		}
		return isText ? value : macro @:pos(value.pos) ($value : $expected);
	}

	/**
		The attributes of an association: `cardsAttributes: [{title: "One"}]`, the
		value that a form with `fields_for` sends. Rails names it after the
		association, and the attributes are those of its model.

		Rails reads them only when the model has `accepts_nested_attributes_for` and
		the controller permits them. The test fails when one is missing, because no
		record is written.
	**/
	static function nestedAttributes(model:ClassType, field:ObjectField):Expr {
		var name = StringTools.endsWith(field.field, NESTED_SUFFIX) ? field.field.substr(0, field.field.length - NESTED_SUFFIX.length) : null;
		var association = name == null ? null : Lambda.find(model.fields.get(), candidate -> candidate.name == name);
		var target = association == null ? null : QueryRefs.associationModel(association);
		if (target == null) {
			var known = [for (column in model.fields.get()) if (isWritable(column)) column.name];
			Context.error('params field "' + field.field + '" is not a column or an external attribute of ' + model.name + "."
				+ RubyNameSuggestions.hint(field.field, known),
				field.expr.pos);
		}
		var rows = switch (field.expr.expr) {
			case EArrayDecl(rows): rows;
			case _: [field.expr];
		}
		NestedAttributes.checkUse(model, field.field, [
			for (row in rows)
				for (attribute in objectFields(row))
					{name: attribute.field, pos: attribute.expr.pos}
		], field.expr.pos);
		return if (!association.meta.has(":hasMany")) {
			nestedRow(target, field.expr);
		} else switch (field.expr.expr) {
			case EArrayDecl(rows):
				macro @:pos(field.expr.pos) rails.test.RequestParams.nestedList([$a{rows.map(row -> nestedRow(target, row))}]);
			case _:
				Context.error('params field "'
					+ field.field
					+ '" needs a list of attributes, for example [{id: 1}], because '
					+ model.name
					+ ' has many $name.',
					field.expr.pos);
		}
	}

	static function objectFields(attributes:Expr):Array<ObjectField> {
		return switch (attributes.expr) {
			case EObjectDecl(fields): fields;
			case _: [];
		}
	}

	static function nestedRow(model:ClassType, attributes:Expr):Expr {
		var checked = attributesOf(model, attributes, true);
		return macro @:pos(attributes.pos) rails.test.RequestParams.nested($checked);
	}

	static inline final NESTED_SUFFIX = "Attributes";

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
						Context.error('RequestParams.model field "' + field.field + '" is not a @:railsColumn field on ' + model.name + ".", field.expr.pos);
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
