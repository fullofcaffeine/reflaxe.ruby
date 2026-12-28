package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.MetaAccess;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyNameSuggestions;
import reflaxe.ruby.rails.RailsStrongParams;
#else
import haxe.macro.Expr;
#end
import reflaxe.ruby.naming.RubyNaming;

#if macro
private typedef FieldInfo = {
	name:String,
	model:Null<String>,
	?owner:ClassType,
	pos:Position
}

private typedef PermitSpec = {
	name:String,
	model:Null<String>,

	/** The model of a field ref. **/
	?owner:ClassType,
	children:Null<Array<PermitSpec>>,
	pos:Position
}

/** What `permit` must accept in a column beyond one plain value. **/
private enum ColumnShape {
	Scalar;

	/** An array of strings, numbers or booleans: `tags: []`. **/
	ScalarList;

	/** A JSON column, which can hold any JSON value. **/
	Json;
}
#end

class ParamsMacro {
	public static macro function requirePermit(params:Expr, root:Expr, fields:Expr, ?nested:Expr):Expr {
		return UserCode.expand(() -> {
			var rootModel = typedRailsModelKey(root);
			var permit = permitSpecs(fields);
			if (nested != null && !isNullExpr(nested)) {
				permit = permit.concat(nestedPermitRootSpecs(nested));
			}
			validateFieldModels(root, rootModel, topLevelFieldInfos(permit));
			var owner = rootClass(root);
			checkNested(owner, permit);
			var permitted = permitCall(macro $params.requireParam($root), owner, permit);
			// The macro knows the ModelKey<T> owner. Feed that type back as an expected
			// `PermittedParams<T>` result so Haxe retains the Rails strong-params runtime
			// object without a Dynamic/cast boundary.
			return {
				expr: ECheckType(permitted, permittedParamsComplexType(railsModelComplexType(root))),
				pos: permitted.pos
			};
		});
	}

	#if macro
	/** Checks each list of nested attributes with the model that it belongs to, also inside another list. **/
	static function checkNested(owner:Null<ClassType>, specs:Array<PermitSpec>):Void {
		for (spec in specs) {
			if (spec.children != null) {
				NestedAttributes.checkUse(owner, spec.name, [for (child in spec.children) {name: child.name, pos: child.pos}], spec.pos);
				var association = owner == null ? null : NestedAttributes.associationOf(owner, spec.name);
				if (association != null) {
					checkNested(QueryRefs.associationModel(association), spec.children);
				}
			}
		}
	}
	#end

	public static macro function mergeField(params:Expr, field:Expr, value:Expr):Expr {
		return UserCode.expand(() -> {
			var info = fieldInfo(field);
			if (info.model == null) {
				UserCode.reject("ParamsMacro.mergeField expects a generated RailsHx model field ref such as Todo.f.userId.", field);
			}
			var paramsModel = typedPermittedParamsModel(params);
			if (paramsModel != null && info.model != null && !sameModelName(paramsModel, info.model)) {
				Context.error("ParamsMacro.mergeField field refs must belong to the same model as the permitted params value.", field.pos);
			}
			return macro rails.action_controller.ParamsRuntime.mergeField($params, $field, $value);
		});
	}

	#if macro
	/** The expansion of `ControllerDsl.permit`. **/
	public static function permit(model:Expr, attributes:Null<Expr>):Expr {
		var unfinished = EditorRequest.unfinishedCall(attributes, "attributes:Expr", [model]);
		if (unfinished != null) {
			return unfinished;
		}
		return UserCode.expand(() -> {
			var type = switch (UserCode.typeExpr(model).expr) {
				case TTypeExpr(TClassDecl(ref)) if (ref.get().meta.has(":railsModel")): ref.get();
				case _: Context.error("permit expects a @:railsModel class, for example permit(Todo, [title, notes]).", model.pos);
			}
			switch (attributes.expr) {
				case EArrayDecl(Lambda.find(_, EditorRequest.atCursor) => name) if (name != null):
					return EditorRequest.nameAtCursor(name, TAnonymous([
						for (field in permittable(type))
							{name: field.name, kind: FVar(Context.toComplexType(field.type)), pos: field.pos}
					]));
				case _:
			}
			var names = switch (attributes.expr) {
				case EArrayDecl(values): [for (value in values) permittedAttribute(type, value)];
				case _: Context.error("permit expects a list of attribute names, for example permit(Todo, [title, notes]).", attributes.pos);
			}
			var owner = Context.toComplexType(Context.getType(type.pack.concat([type.name]).join(".")));
			var permitted = permitCall(macro this.params().requireParam($model.railsParamKey), type, names);
			return macro($permitted : rails.action_controller.PermittedParams<$owner>);
		});
	}

	static function permittable(model:ClassType):Array<ClassField> {
		return model.fields.get().filter(field -> field.meta.has(":railsColumn") || field.meta.has(":railsExternalAttribute"));
	}

	static function permittedAttribute(model:ClassType, expr:Expr):PermitSpec {
		var known = permittable(model);
		var name = switch (expr.expr) {
			case EConst(CIdent(name)): name;
			case _: Context.error("permit expects the name of an attribute of "
					+ model.name
					+ ", such as title. For nested params, use ParamsMacro.requirePermit.", expr.pos);
		}
		for (field in known) {
			if (field.name == name) {
				return {
					name: metaStringParam(field.meta, ":native", 0) ?? name,
					model: null,
					children: null,
					pos: expr.pos
				};
			}
		}
		return Context.error('permit: ${model.name} has no attribute "$name".'
			+ RubyNameSuggestions.hint(name, [for (field in known) field.name])
			+ " Declare it with @:railsColumn, or with @:railsExternalAttribute when it is not a column.",
			expr.pos);
	}

	static function permitSpecs(expr:Expr):Array<PermitSpec> {
		return switch (expr.expr) {
			case EArrayDecl(values):
				var specs:Array<PermitSpec> = [];
				for (value in values) {
					specs = specs.concat(permitSpecValue(value));
				}
				specs;
			case _:
				Context.error("ParamsMacro.requirePermit expects an array literal of field names or nested permit specs, for example [Todo.f.title, Todo.f.notes].",
					expr.pos);
				[];
		}
	}

	static function isNullExpr(expr:Expr):Bool {
		return switch (expr.expr) {
			case EConst(CIdent("null")):
				true;
			case _:
				false;
		}
	}

	static function permitSpecValue(expr:Expr):Array<PermitSpec> {
		return switch (expr.expr) {
			case EObjectDecl(fields):
				[
					for (field in fields)
						{
							name: field.field,
							model: null,
							children: nestedPermitSpecs(field.expr),
							pos: field.expr.pos
						}
				];
			case _:
				var info = fieldInfo(expr);
				[
					{
						name: info.name,
						model: info.model,
						owner: info.owner,
						children: null,
						pos: expr.pos
					}
				];
		}
	}

	static function nestedPermitSpecs(expr:Expr):Array<PermitSpec> {
		return switch (expr.expr) {
			case EArrayDecl(values):
				var specs:Array<PermitSpec> = [];
				for (value in values) {
					specs = specs.concat(permitSpecValue(value));
				}
				specs;
			case _:
				Context.error("ParamsMacro.requirePermit nested permit specs must use array literals.", expr.pos);
				[];
		}
	}

	static function nestedPermitRootSpecs(expr:Expr):Array<PermitSpec> {
		return switch (expr.expr) {
			case EObjectDecl(fields):
				[
					for (field in fields)
						{
							name: field.field,
							model: null,
							children: nestedPermitSpecs(field.expr),
							pos: field.expr.pos
						}
				];
			case _:
				Context.error("ParamsMacro.requirePermit nested root specs must use an object literal.", expr.pos);
				[];
		}
	}

	static function topLevelFieldInfos(specs:Array<PermitSpec>):Array<FieldInfo> {
		return [
			for (spec in specs)
				if (spec.children == null) {name: spec.name, model: spec.model, pos: spec.pos}
		];
	}

	/** The typed `permit` call. `owner` holds the columns of the top-level names. **/
	static function permitCall(params:Expr, owner:Null<ClassType>, specs:Array<PermitSpec>):Expr {
		var json = [
			for (spec in specs)
				if (spec.children == null && columnShape(owner, spec, specs) == Json) spec
		];
		if (json.length == 0) {
			return macro $params.permit($e{permitArrayExpr(specs, owner)});
		}
		var filters = permitArrayExpr(specs.filter(spec -> !json.contains(spec)), owner);
		var columns = macro $v{[for (spec in json) RubyNaming.toMethodName(spec.name)]};
		return macro rails.action_controller.ParamsRuntime.permitWithColumns($params, $filters, $columns);
	}

	/** `siblings` is the list with `spec`: an object for the same name in it is the exact choice of the author. **/
	static function columnShape(owner:Null<ClassType>, spec:PermitSpec, siblings:Array<PermitSpec>):ColumnShape {
		if (owner == null || Lambda.exists(siblings, other -> other.children != null && sameRubyName(other.name, spec.name))) {
			return Scalar;
		}
		var column = columnOf(owner, spec);
		if (column == null) {
			return Scalar;
		}
		var type = Context.followWithAbstracts(column.type);
		if (column.meta.has(":railsColumn")) {
			switch (columnDbType(column.meta)) {
				case "json" | "jsonb":
					return Json;
				case null if (isJsonValue(type)):
					return Json;
				case _:
			}
		}
		return switch (type) {
			case TInst(_.get() => {pack: [], name: "Array"}, [element]) if (JsonPermit.isPlain(element)): ScalarList;
			case _: Scalar;
		}
	}

	static function columnOf(owner:ClassType, spec:PermitSpec):Null<ClassField> {
		return Lambda.find(permittable(owner), field -> sameRubyName(field.name, spec.name)
			|| metaStringParam(field.meta, ":native", 0) == spec.name);
	}

	/** The Haxe types of which `RailsColumnTypes` makes a `json` column. An array of plain values has its own filter. **/
	static function isJsonValue(type:haxe.macro.Type):Bool {
		return switch (Context.followWithAbstracts(type)) {
			case TDynamic(_) | TAnonymous(_): true;
			case TInst(_.get() => {pack: [], name: "Array"}, [element]): isJsonValue(element);
			case _: false;
		}
	}

	/** `cardData` and `card_data` are one key of the request. **/
	static function sameRubyName(left:String, right:String):Bool {
		return RubyNaming.toMethodName(left) == RubyNaming.toMethodName(right);
	}

	static function columnDbType(meta:MetaAccess):Null<String> {
		return switch (meta.extract(":railsColumn")[0]?.params) {
			case [{expr: EObjectDecl(options)}]:
				switch (Lambda.find(options, option -> option.field == "dbType")?.expr.expr) {
					case EConst(CString(name, _)): name;
					case _: null;
				}
			case _: null;
		}
	}

	static function rootClass(root:Expr):Null<ClassType> {
		var model = railsModelComplexType(root);
		return model == null ? null : modelClass(Context.resolveType(model, root.pos));
	}

	static function modelClass(type:Null<haxe.macro.Type>):Null<ClassType> {
		return switch (type == null ? null : TypeTools.follow(type)) {
			case TInst(ref, _): ref.get();
			case _: null;
		}
	}

	static function permitArrayExpr(specs:Array<PermitSpec>, ?owner:ClassType):Expr {
		return {
			expr: EArrayDecl([for (spec in specs) for (filter in permitFilters(spec, owner, specs)) filter]),
			pos: Context.currentPos()
		};
	}

	static function permitFilters(spec:PermitSpec, owner:Null<ClassType>, siblings:Array<PermitSpec>):Array<Expr> {
		var name = RailsStrongParams.keyName(spec.name);
		if (spec.children != null) {
			return [chosenFilter(spec, owner)];
		}
		var scalar = macro rails.action_controller.PermitSpec.field($v{name});
		var model = owner ?? spec.owner;
		return switch (columnShape(model, spec, siblings)) {
			case Scalar: [scalar];
			case ScalarList: [scalar, nestedFilter(name, [])];
			case Json:
				// The filter for an array of objects is first: for a list of plain values it gives
				// an empty list, and the last filter replaces that.
				var column = columnOf(model, spec);
				var rows = JsonPermit.rowFilters(name, model.name + "." + column.name, column.type, spec.pos);
				[scalar].concat(rows).concat([
					macro rails.action_controller.PermitSpec.object($v{name}),
					nestedFilter(name, [])
				]);
		}
	}

	/**
		The filter for a name with a list of keys. In a JSON column these are keys of
		the value, which have the names of its Haxe type: `prefs: ["fontSize"]` is
		`{prefs: [:fontSize]}`. In nested attributes they are columns of the other model.
	**/
	static function chosenFilter(spec:PermitSpec, model:Null<ClassType>):Expr {
		var name = RailsStrongParams.keyName(spec.name);
		var related:Null<ClassType> = null;
		if (model != null) {
			var column = columnOf(model, spec);
			if (column != null && columnShape(model, spec, []) == Json) {
				return macro rails.action_controller.PermitSpec.nested($v{name}, $a{chosenKeys(spec.children, column.type)});
			}
			var association = NestedAttributes.associationOf(model, spec.name);
			related = association == null ? null : QueryRefs.associationModel(association);
		}
		var filters = [
			for (child in spec.children)
				for (filter in (child.children == null ? permitFilters(child, null, spec.children) : [chosenFilter(child, related)]))
					filter
		];
		return macro rails.action_controller.PermitSpec.nested($v{name}, $a{filters});
	}

	/** The keys of a JSON value of the type `type`. A key that the type does not have gets the usual Ruby spelling, as each key of a `Dynamic` value does. **/
	static function chosenKeys(specs:Array<PermitSpec>, type:Null<haxe.macro.Type>):Array<Expr> {
		return [
			for (spec in specs) {
				var value = type == null ? null : JsonPermit.valueType(type, spec.name);
				var name = value == null ? RailsStrongParams.keyName(spec.name) : spec.name;
				var exact = value == null ? macro false : macro true;
				spec.children == null ? macro rails.action_controller.PermitSpec.field($v{name},
					$exact) : macro rails.action_controller.PermitSpec.nested($v{name}, $a{chosenKeys(spec.children, value)}, $exact);
			}
		];
	}

	static function nestedFilter(name:String, children:Array<PermitSpec>):Expr {
		return macro rails.action_controller.PermitSpec.nested($v{name}, $e{permitArrayExpr(children)});
	}

	static function fieldInfo(expr:Expr):FieldInfo {
		return switch (expr.expr) {
			case EConst(CString(value, _)):
				{name: value, model: null, pos: expr.pos};
			case _:
				var sourceInfo = sourceRailsFieldInfo(expr);
				var info = sourceInfo == null ? typedRailsFieldInfo(expr) : extractRailsFieldInfo(UserCode.typeExpr(expr));
				if (info == null) {
					UserCode.reject("ParamsMacro.requirePermit fields must be string literals or generated RailsHx model field refs such as Todo.f.title.",
						expr);
				}
				if (sourceInfo != null && info.model == null) {
					info.model = sourceInfo.model;
				}
				info;
		}
	}

	static function typedRailsFieldInfo(expr:Expr):Null<FieldInfo> {
		return try {
			extractRailsFieldInfo(UserCode.typeExpr(expr));
		} catch (_:Dynamic) {
			null;
		}
	}

	static function typedRailsModelKey(expr:Expr):Null<String> {
		var typedModel = try {
			extractRailsModelKey(UserCode.typeExpr(expr));
		} catch (_:Dynamic) {
			null;
		}
		if (typedModel != null) {
			return typedModel;
		}
		return sourceRailsModelKey(expr);
	}

	static function typedRailsModelType(expr:Expr):Null<haxe.macro.Type> {
		return try {
			extractRailsModelType(UserCode.typeExpr(expr));
		} catch (_:Dynamic) {
			// Haxe's macro typer can throw non-Exception compiler values. This local
			// probe only enables a typed fallback; canonical ModelKey source syntax is
			// resolved without this seam and no Dynamic reaches the returned API.
			null;
		}
	}

	static function extractRailsModelType(expr:TypedExpr):Null<haxe.macro.Type> {
		return switch (expr.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, _):
				extractRailsModelType(inner);
			case _:
				genericModelType(expr.t, "ModelKey");
		}
	}

	static function railsModelComplexType(expr:Expr):Null<ComplexType> {
		var sourceName = sourceRailsModelKey(expr);
		if (sourceName != null) {
			var parts = sourceName.split(".");
			return TPath({pack: parts.slice(0, parts.length - 1), name: parts[parts.length - 1]});
		}
		var typed = typedRailsModelType(expr);
		return typed == null ? null : TypeTools.toComplexType(typed);
	}

	static function permittedParamsComplexType(modelType:Null<ComplexType>):ComplexType {
		var owner = modelType == null ? (macro :rails.action_controller.Params) : modelType;
		return TPath({
			pack: ["rails", "action_controller"],
			name: "PermittedParams",
			params: [TPType(owner)]
		});
	}

	static function typedPermittedParamsModel(expr:Expr):Null<String> {
		return try {
			permittedParamsModelName(UserCode.typeof(expr));
		} catch (_:Dynamic) {
			// Same macro-typer seam as typedRailsModelType; failure falls back to the
			// nominal Haxe signature, which still rejects incompatible model scopes.
			null;
		}
	}

	static function permittedParamsModelName(type:haxe.macro.Type):Null<String> {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, params):
				var cls = classRef.get();
				if (cls.pack.join(".") == "rails.action_controller" && cls.name == "PermittedParams" && params.length == 1) {
					typeName(params[0]);
				} else {
					null;
				}
			case _: null;
		}
	}

	static function sourceRailsFieldInfo(expr:Expr):Null<FieldInfo> {
		return switch (expr.expr) {
			case EField(owner, field) if (sourceFieldsOwnerModel(owner) != null):
				{name: field, model: sourceFieldsOwnerModel(owner), pos: expr.pos};
			case EField(owner, field) if (StringTools.endsWith(field, "Field")):
				{name: field.substr(0, field.length - "Field".length), model: sourceExprName(owner), pos: expr.pos};
			case EParenthesis(inner) | ECheckType(inner, _):
				sourceRailsFieldInfo(inner);
			case _:
				null;
		}
	}

	static function sourceFieldsOwnerModel(expr:Expr):Null<String> {
		return switch (expr.expr) {
			case EField(owner, "fields" | "f"):
				sourceExprName(owner);
			case EParenthesis(inner) | ECheckType(inner, _):
				sourceFieldsOwnerModel(inner);
			case _:
				null;
		}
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

	static function extractRailsModelKey(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, _):
				extractRailsModelKey(inner);
			case TField(_, access) if (fieldAccessRawName(access) == "railsParamKey"):
				var model = genericModelName(expr.t, "ModelKey");
				model == null ? fieldAccessOwnerModelName(access) : model;
			case _:
				genericModelName(expr.t, "ModelKey");
		}
	}

	static function extractRailsFieldInfo(expr:TypedExpr):Null<FieldInfo> {
		return switch (expr.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, _):
				extractRailsFieldInfo(inner);
			case TField(_, access):
				var model = genericModelName(expr.t, "Field");
				var name = fieldAccessRailsFieldName(access);
				if (name == null) {
					name = fieldAccessGeneratedFieldName(access);
				}
				if (name != null && model == null) {
					model = fieldAccessOwnerModelName(access);
				}
				name == null ? null : {
					name: name,
					model: model,
					owner: modelClass(genericModelType(expr.t, "Field") ?? genericModelType(expr.t, "NullableField")),
					pos: expr.pos
				};
			case TConst(TString(value)):
				{name: value, model: null, pos: expr.pos};
			case _:
				null;
		}
	}

	static function validateFieldModels(root:Expr, rootModel:Null<String>, fields:Array<FieldInfo>):Void {
		var expected = rootModel;
		for (field in fields) {
			if (field.model == null) {
				continue;
			}
			if (expected == null) {
				expected = field.model;
				continue;
			}
			if (!sameModelName(field.model, expected)) {
				// `rootModel` comes from the source text when `root` has an error.
				UserCode.typeExpr(root);
				Context.error("ParamsMacro.requirePermit field refs must belong to the same model as the typed params root.", field.pos);
			}
		}
	}

	static function sameModelName(left:String, right:String):Bool {
		if (left == right) {
			return true;
		}
		if (left.indexOf(".") >= 0 && right.indexOf(".") >= 0) {
			return false;
		}
		return shortModelName(left) == shortModelName(right);
	}

	static function shortModelName(name:String):String {
		var parts = name.split(".");
		return parts[parts.length - 1];
	}

	static function fieldAccessRailsFieldName(access:FieldAccess):Null<String> {
		var meta = switch (access) {
			case FInstance(_, _, field) | FStatic(_, field): field.get().meta;
			case FAnon(fieldRef) | FClosure(_, fieldRef): fieldRef.get().meta;
			case FEnum(_, field): field.meta;
			case FDynamic(_): null;
		}
		return metaStringParam(meta, ":railsField", 0);
	}

	static function fieldAccessGeneratedFieldName(access:FieldAccess):Null<String> {
		var raw = fieldAccessRawName(access);
		return StringTools.endsWith(raw, "Field") ? raw.substr(0, raw.length - "Field".length) : null;
	}

	static function fieldAccessRawName(access:FieldAccess):String {
		return switch (access) {
			case FInstance(_, _, field) | FStatic(_, field): field.get().name;
			case FAnon(fieldRef) | FClosure(_, fieldRef): fieldRef.get().name;
			case FEnum(_, field): field.name;
			case FDynamic(name): name;
		}
	}

	static function fieldAccessOwnerModelName(access:FieldAccess):Null<String> {
		return switch (access) {
			case FStatic(classRef, _):
				var cls = classRef.get();
				(cls.pack.length == 0 ? "" : cls.pack.join(".") + ".") + cls.name;
			case _:
				null;
		}
	}

	static function metaStringParam(meta:Null<MetaAccess>, name:String, index:Int):Null<String> {
		if (meta == null) {
			return null;
		}
		var entries = meta.extract(name);
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length <= index) {
			return null;
		}
		return switch (entries[0].params[index].expr) {
			case EConst(CString(value, _)): value;
			case _: null;
		}
	}

	static function genericModelName(type:haxe.macro.Type, expectedName:String):Null<String> {
		var modelType = genericModelType(type, expectedName);
		return modelType == null ? null : typeName(modelType);
	}

	static function genericModelType(type:haxe.macro.Type, expectedName:String):Null<haxe.macro.Type> {
		return switch (type) {
			case TAbstract(absRef, params):
				var abs = absRef.get();
				if (abs.pack.join(".") == "rails.active_record" && abs.name == expectedName && params.length > 0) {
					params[0];
				} else {
					null;
				}
			case TLazy(lazy):
				genericModelType(lazy(), expectedName);
			case TType(_, params) if (params.length > 0):
				genericModelType(params[0], expectedName);
			case _:
				null;
		}
	}

	static function typeName(type:haxe.macro.Type):String {
		return switch (type) {
			case TInst(classRef, _):
				var cls = classRef.get();
				(cls.pack.length == 0 ? "" : cls.pack.join(".") + ".") + cls.name;
			case TType(typeRef, params):
				typeName(Context.follow(type));
			case TAbstract(absRef, _):
				var abs = absRef.get();
				(abs.pack.length == 0 ? "" : abs.pack.join(".") + ".") + abs.name;
			case TLazy(lazy):
				typeName(lazy());
			case _:
				Std.string(type);
		}
	}
	#end
}
