package rails.macros;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.TypingWarnings;
import reflaxe.macros.UserCode;
import reflaxe.ruby.compiler.RubyKeywordRecords;
import reflaxe.ruby.naming.RubyNameSuggestions;
import reflaxe.ruby.naming.RubyNaming;

/**
	`@:acceptsNestedAttributes({...})` on an association of a model, the typed
	form of `accepts_nested_attributes_for`.

	Why: a form can save a record together with the records of an association.
	Rails reads their values from `cards_attributes`, and only when the model
	accepts them. The metadata is on the association field, so its name cannot be
	wrong.

	What: `validate` checks the options in the build macro of the model, `lines`
	writes the Ruby, `writeFields` gives `create` and `update` the typed rows, and
	`checkUse` finds a permit list, a form or test params that name nested
	attributes the model does not accept.

	Boundary: the class can also accept them in Ruby code that Haxe does not see.
	`{external: true}` tells Haxe so. Without it, `checkUse` gives a warning
	(RHX2056), and none for a Rails-owned model or for a model with Ruby code in
	its class body.
**/
class NestedAttributes {
	public static inline final META = ":acceptsNestedAttributes";

	/** Makes RHX2056 an error. **/
	static inline final STRICT_DEFINE = "reflaxe_ruby_strict_nested_attributes";

	/** Ruby code of the app has the `accepts_nested_attributes_for`, for example an initializer. **/
	static inline final EXTERNAL = "external";

	static inline final ALL_BLANK = "allBlank";

	static final OPTIONS = ["allowDestroy", "rejectIf", "limit", "updateOnly", EXTERNAL];

	/** Metadata that runs Ruby code in the class body of the model. **/
	static final RUBY_CODE = [":rubyInclude", ":rubyPrepend", ":rubyExtend", ":railsClassMacro"];

	#if macro
	/**
		Checks the metadata of one model field. `kind` is `:hasMany`, `:hasOne`,
		`:belongsTo`, or the empty string. `members` has the fields of the model,
		and `target` is the type of the associated model.
	**/
	public static function validate(field:Field, meta:MetadataEntry, kind:String, polymorphic:Bool, members:Array<Field>, target:ComplexType):Void {
		if (kind == "") {
			UserCode.fail("@:acceptsNestedAttributes belongs on an association. Put it on a @:hasMany, @:hasOne or @:belongsTo field of this model.", meta.pos);
		}
		if (polymorphic) {
			UserCode.fail('@:acceptsNestedAttributes cannot stand on the polymorphic association '
				+ field.name
				+ ": Rails does not know which class to build.",
				meta.pos);
		}
		var options = switch (meta.params) {
			case null | []: [];
			case [{expr: EObjectDecl(options)}]: options;
			case params:
				UserCode.fail("@:acceptsNestedAttributes expects one options object, for example @:acceptsNestedAttributes({allowDestroy: true}).",
					params[0].pos);
		}
		for (option in options) {
			var problem = switch [option.field, option.expr.expr] {
				case ["allowDestroy" | "updateOnly", EConst(CIdent("true" | "false"))]: option.field == "updateOnly" && kind == ":hasMany" ? "has no effect on @:hasMany. Rails finds the record of a list by its id. Remove it" : null;
				case ["allowDestroy" | "updateOnly", _]: "must be true or false";
				case ["rejectIf", EConst(CString(ALL_BLANK, _))]: null;
				case ["rejectIf", EConst(CIdent(name))]: rejectMethodProblem(option, name, members, target);
				case ["rejectIf", _]:
					'must be "allBlank", which ignores a record whose values are all empty, or the name of a method of this model without quotes';
				case [EXTERNAL, EConst(CIdent("true"))]:
					options.length == 1 ? null : "stands alone: the Ruby code has the other options";
				case [EXTERNAL, _]: "must be true";
				case ["limit", EConst(CInt(value, _))] if (Std.parseInt(value) > 0):
					kind == ":hasMany" ? null : "has no effect on an association with one record. Remove it";
				case ["limit", _]: "must be a positive Int literal";
				case _: "is unknown." + RubyNameSuggestions.hint(option.field, OPTIONS) + " Supported options: " + OPTIONS.join(", ");
			}
			if (problem != null) {
				UserCode.fail("@:acceptsNestedAttributes option " + option.field + " " + problem + ".", option.expr.pos);
			}
		}
	}

	/**
		Checks `rejectIf: methodName`. Rails calls the method with the values of one
		record, or without them when it takes no argument.
	**/
	static function rejectMethodProblem(option:ObjectField, name:String, members:Array<Field>, target:ComplexType):Null<String> {
		var methods = [
			for (member in members)
				if (member.kind.match(FFun(_)) && member.name != "new") member.name
		];
		var method = Lambda.find(members, member -> member.name == name && methods.contains(name));
		var signature = "function " + name + "(values:NestedValues<" + shortName(target) + ">):Bool";
		if (method == null) {
			return 'names no method "$name" of this model.' + RubyNameSuggestions.hint(name, methods) + " Declare " + signature
				+ ", which returns true for a record to ignore";
		}
		var fn = switch (method.kind) {
			case FFun(fn): fn;
			case _: return null;
		}
		var argument = fn.args[0]?.type;
		var wrong = method.access.contains(AStatic)
			|| fn.args.length > 1
			|| !(fn.ret == null || shortName(fn.ret) == "Bool")
			|| (fn.args.length == 1
				&& (shortName(argument) != "NestedValues" || shortName(firstParameter(argument)) != shortName(target)));
		if (wrong) {
			return "needs an instance method with this signature: " + signature + ". The argument is optional";
		}
		// Only the class macro calls the method, so a dead code pass must not remove it.
		method.meta = (method.meta ?? []).concat([{name: ":keep", pos: option.expr.pos}]);
		var native = Lambda.find(method.meta, entry -> entry.name == ":native");
		option.expr = {
			expr: EConst(CString(switch (native?.params) {
				case [{expr: EConst(CString(rubyName, _))}]: rubyName;
				case _: RubyNaming.toMethodName(name);
			})),
			pos: option.expr.pos
		};
		return null;
	}

	static function shortName(type:Null<ComplexType>):Null<String> {
		return switch (type) {
			case TPath(path): path.sub ?? path.name;
			case _: null;
		}
	}

	static function firstParameter(type:Null<ComplexType>):Null<ComplexType> {
		return switch (type) {
			case TPath({params: [TPType(parameter)]}): parameter;
			case _: null;
		}
	}

	/** True for `@:acceptsNestedAttributes({external: true})`. **/
	public static function isExternal(meta:MetadataEntry):Bool {
		return hasTrueOption(meta, EXTERNAL);
	}

	/**
		The keywords that `create`, `createBang`, `build` and `update` take for the
		nested attributes of a model: `cardsAttributes:Array<{?title:String}>`.

		A row has what `rowOf` reads from the associated model, which are its columns
		and its own nested attributes. It also has the `id` of a record that exists,
		and `_destroy` when the association allows it. `@:rubyKeywordRecords` gives
		the keys of a row their Rails names.
	**/
	public static function writeFields(members:Array<Field>, rowOf:Field->Array<Field>):Array<Field> {
		var written:Array<Field> = [];
		for (member in members) {
			var accepts = Lambda.find(member.meta ?? [], entry -> entry.name == META);
			var name = member.name + "Attributes";
			// An app can already have a virtual attribute with this name.
			if (accepts == null || Lambda.exists(members, other -> other.name == name)) {
				continue;
			}
			var row = rowOf(member);
			if (!Lambda.exists(row, column -> column.name == "id")) {
				row.push(rowField("id", macro :Int, member.pos));
			}
			if ((isExternal(accepts) || hasTrueOption(accepts, "allowDestroy"))
				&& !Lambda.exists(row, column -> column.name == "_destroy")) {
				row.push(rowField("_destroy", macro :Bool, member.pos));
			}
			var type = ComplexType.TAnonymous(row);
			var isList = Lambda.exists(member.meta, entry -> entry.name == ":hasMany");
			var field = rowField(name, isList ? macro :Array<$type> : type, EditorRequest.namePosition(member));
			field.meta.push({name: RubyKeywordRecords.META, pos: member.pos});
			written.push(field);
		}
		return written;
	}

	/** The associations with the metadata. An app can already have a virtual attribute with the name of the keyword: `names` has the members of the model. **/
	public static function accepting(associations:Array<Field>, names:Array<String>):Array<Field> {
		return associations.filter(field -> Lambda.exists(field.meta ?? [], entry -> entry.name == META)
			&& !names.contains(field.name + "Attributes"));
	}

	/**
		Gives `fields`, which are read from the source of a model, the metadata
		that `writeFields` reads. `source` is the text of the class.
	**/
	public static function acceptingFromSource(fields:Array<Field>, source:String):Array<Field> {
		for (field in fields) {
			var declaration = new EReg("\\bvar\\s+" + field.name + "\\b", "");
			var before = declaration.match(source) ? declaration.matchedLeft() : "";
			// The metadata of the field stands after the end of the field before it.
			var metadata = before.substr(before.lastIndexOf(";") + 1);
			var options = metadata.substr(metadata.indexOf("@" + META));
			var params = [
				for (option in ["allowDestroy", EXTERNAL])
					if (new EReg("\\b" + option + "\\s*:\\s*true\\b", "").match(options)) {field: option, expr: macro true}
			];
			field.meta = [
				{name: META, params: [{expr: EObjectDecl(params), pos: field.pos}], pos: field.pos}
			];
			if (metadata.indexOf("@:hasMany") >= 0) {
				field.meta.push({name: ":hasMany", pos: field.pos});
			}
		}
		return fields;
	}

	static function rowField(name:String, type:ComplexType, pos:Position):Field {
		var meta:Metadata = [{name: ":optional", pos: pos}];
		if (name == "_destroy") {
			// The naming rule removes the first `_`, and Rails reads `_destroy`.
			meta.push({name: ":native", params: [macro $v{name}], pos: pos});
		}
		return {
			name: name,
			access: [],
			kind: FVar(type, null),
			meta: meta,
			pos: pos
		};
	}

	/** The association whose nested attributes have the request key `key`: `cards` for `cardsAttributes`. **/
	public static function associationOf(model:ClassType, key:String):Null<ClassField> {
		return Lambda.find(model.fields.get(),
			field -> QueryRefs.associationModel(field) != null
				&& RubyNaming.toMethodName(field.name + "Attributes") == RubyNaming.toMethodName(key));
	}

	/**
		Warns when `key` names the nested attributes of an association that does
		not accept them, or `_destroy` when the association does not allow it. Rails
		then drops the values, or raises for the unknown attribute. Code that runs
		after typing gives its own `warn`. The result is true after a warning.
	**/
	public static function checkUse(model:Null<ClassType>, key:String, attributes:Array<{final name:String; final pos:Position;}>, pos:Position,
			?warn:(text:String, pos:Position) -> Void):Bool {
		if (model == null || model.isExtern || Lambda.exists(RUBY_CODE, model.meta.has)) {
			return false;
		}
		var association = associationOf(model, key);
		if (association == null) {
			return false;
		}
		var name = association.name;
		var accepts = association.meta.extract(META)[0];
		var destroy = Lambda.find(attributes, attribute -> attribute.name == "_destroy");
		var problem = if (accepts == null) {
			{
				text: model.name +
				'.$name does not accept nested attributes, so Rails cannot save $key. Add @:acceptsNestedAttributes to $name, or @:acceptsNestedAttributes({external: true}) when Ruby code of the app accepts them.',
				pos: pos
			};
		} else if (destroy != null && !hasTrueOption(accepts, "allowDestroy") && !isExternal(accepts)) {
			{
				text: 'Rails ignores _destroy for ' + model.name + '.$name. Write @:acceptsNestedAttributes({allowDestroy: true}) on $name.',
				pos: destroy.pos
			};
		} else {
			return false;
		}
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MODEL_NESTED_ATTRIBUTES) + problem.text;
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, problem.pos);
		}
		(warn ?? TypingWarnings.warn)(message + " Define " + STRICT_DEFINE + " to make this an error.", problem.pos);
		return true;
	}

	static function hasTrueOption(meta:MetadataEntry, name:String):Bool {
		return switch (meta.params) {
			case [{expr: EObjectDecl(options)}]:
				Lambda.exists(options, option -> option.field == name && option.expr.expr.match(EConst(CIdent("true"))));
			case _: false;
		}
	}
	#end

	/** `accepts_nested_attributes_for :cards, allow_destroy: true` for each association with the metadata, but not for an `external` one. **/
	public static function lines(fields:Array<ClassField>):Array<String> {
		return [
			for (field in fields)
				if (field.meta.has(META)) {
					var options = switch (field.meta.extract(META)[0].params) {
						case [{expr: EObjectDecl(options)}]: options;
						case _: [];
					}
					if (Lambda.exists(options, option -> option.field == EXTERNAL)) {
						continue;
					}
					"accepts_nested_attributes_for :" + RubyNaming.toMethodName(field.name) + [
						for (option in options)
							", " + RubyNaming.toMethodName(option.field) + ": " + switch (option.expr.expr) {
								case EConst(CString(ALL_BLANK, _)): ":all_blank";
								case EConst(CString(method, _)): ":" + method;
								case EConst(CIdent(value) | CInt(value, _)): value;
								case _: "nil";
							}
					].join("");
				}
		];
	}
}
#end
