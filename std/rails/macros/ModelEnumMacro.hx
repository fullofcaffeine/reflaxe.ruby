package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyNameSuggestions;

/**
	Build-macro support for `@:railsEnum` on a field whose type is a Haxe
	`enum abstract`.

	Why it exists: Rails `enum` and a Haxe closed value type describe the same
	fact twice. This module reads the values from the enum abstract, so the
	Rails declaration cannot drift from the Haxe type, and `switch` on the
	attribute is exhaustive.

	How it works: `ModelMacro` calls `normalize` for every `@:railsEnum` whose
	field type is not `String` or `Int`. The metadata is checked and then
	rewritten to the mapping shape that the compiler already emits for the
	1.x `@:railsEnum({name: value})` form on `String`/`Int` fields. The compiler
	needs no knowledge of enum abstracts.

	Runtime contract: a Rails enum attribute reads as the enum *name*, a Ruby
	String, whatever the column stores. So the enum abstract must be backed by
	`String`, and each of its values is one Rails enum name. An integer column
	keeps the String-backed abstract and adds `values: {name: 0, ...}`.
**/
@:access(rails.macros.ModelMacro)
class ModelEnumMacro {
	/** Options accepted in the object argument on an enum-abstract field. **/
	static final optionNames = ["values", "validate"];

	/**
		True when the field type is not one of the two 1.x literal-mapping types.
		Those keep the old validator, so existing models compile unchanged.
	**/
	public static function isAbstractBacked(field:Field):Bool {
		var name = ModelMacro.fieldTypeName(field);
		return name != "String" && name != "Int";
	}

	/**
		Checks an enum-abstract `@:railsEnum` and rewrites it for the compiler.

		After this call `meta.params` is `[{name: dbValue, ...}]`, or
		`[{...}, {validate: ...}]`, and the field's `@:railsColumn` carries the
		database type of the stored values when the user did not set `dbType`.
	**/
	public static function normalize(field:Field, meta:MetadataEntry):Void {
		var enumType = resolveEnumAbstract(field);
		var typeName = enumType.name;
		var names = enumValueNames(enumType, field);
		var explicitValues:Null<Expr> = null;
		var validate = false;

		var params = meta.params == null ? [] : meta.params;
		if (params.length > 1) {
			UserCode.fail("@:railsEnum on an enum abstract field expects no arguments or one options object, for example @:railsEnum({validate: true}).",
				params[1].pos);
		}
		if (params.length == 1) {
			switch (params[0].expr) {
				case EObjectDecl(options):
					for (option in options) {
						switch (option.field) {
							case "values":
								explicitValues = option.expr;
							case "validate":
								if (!ModelMacro.isBoolExpr(option.expr)) {
									UserCode.fail("@:railsEnum option validate must be a Bool literal.", option.expr.pos);
								}
								validate = ModelMacro.isTrueExpr(option.expr);
							case _:
								// The 1.x form puts the mapping directly in this object. On an
								// enum abstract field the names come from the type, so a stray
								// name here is most likely that old shape.
								UserCode.fail("@:railsEnum unknown option "
									+ option.field
									+ "."
									+ RubyNameSuggestions.hint(option.field, optionNames)
									+ " The enum names come from "
									+ typeName
									+
									", so write @:railsEnum, or @:railsEnum({values: {...}}) to map each name to a different stored value. Supported options: "
									+ optionNames.join(", ")
									+ ".",
									option.expr.pos);
						}
					}
				case _:
					UserCode.fail("@:railsEnum on an enum abstract field expects no arguments or one options object, for example @:railsEnum({validate: true}).",
						params[0].pos);
			}
		}

		var mapping = explicitValues == null ? identityMapping(names, meta.pos) : checkedExplicitMapping(explicitValues, names, typeName);
		var storedKind = mappingKind(mapping);
		applyColumnContract(field, mapping, storedKind, typeName);

		var rewritten:Array<Expr> = [{expr: EObjectDecl(mapping), pos: meta.pos}];
		if (validate) {
			// Rails `validate: true` also rejects nil. A nullable column keeps nil
			// legal with the documented `validate: {allow_nil: true}` form.
			var validateExpr = ModelMacro.nullableInnerComplexType(ModelMacro.fieldValueType(field)) == null ? macro true : macro {allowNil: true};
			rewritten.push({expr: EObjectDecl([{field: "validate", expr: validateExpr}]), pos: meta.pos});
		}
		meta.params = rewritten;
	}

	/**
		Resolves the field type to its enum abstract declaration.

		`Context.resolveType` is used because a build macro only has the syntax
		of the field type. It resolves the name through the model module's own
		imports, the same way the compiler will type the field.
	**/
	static function resolveEnumAbstract(field:Field):AbstractType {
		var shape = "@:railsEnum "
			+ field.name
			+ " must be a String or Int field with a literal mapping, or a field whose type is an enum abstract over String.";
		var complexType = ModelMacro.fieldValueType(field);
		var inner = ModelMacro.nullableInnerComplexType(complexType);
		var resolved = try {
			Context.resolveType(inner == null ? complexType : inner, field.pos);
		} catch (error:haxe.macro.Expr.Error) {
			UserCode.fail(shape + " The type could not be resolved: " + error.message, field.pos);
		}
		return switch (resolved) {
			case TAbstract(ref, _):
				var abstractType = ref.get();
				if (!abstractType.meta.has(":enum")) {
					UserCode.fail(shape + " " + abstractType.name + " is an abstract, but not an `enum abstract`.", field.pos);
				}
				switch (Context.follow(abstractType.type)) {
					case TInst(underlying, _) if (underlying.get().name == "String" && underlying.get().pack.length == 0):
					case TAbstract(underlying, _) if (underlying.get().name == "Int" && underlying.get().pack.length == 0):
						// Rails returns the enum name, a String, when it reads an
						// integer enum column. An Int-backed Haxe value could never
						// equal that attribute, so this fails closed.
						UserCode.fail("@:railsEnum "
							+ field.name
							+ ": "
							+ abstractType.name
							+ " is backed by Int, but Rails reads an enum attribute as its name, a String, even for an integer column. Back "
							+ abstractType.name
							+ " with String, one value per Rails enum name, and keep the integer column with @:railsEnum({values: {name: 0, ...}}).",
							field.pos);
					case _:
						UserCode.fail(shape + " " + abstractType.name + " is not backed by String.", field.pos);
				}
				abstractType;
			case _:
				UserCode.fail(shape, field.pos);
		}
	}

	/**
		Reads the declared values of the enum abstract in source order.

		Haxe stores each `var Admin = "admin";` as a static field of the
		abstract's implementation class, marked `@:enum @:impl`, with a typed
		constant expression. Each value becomes a Rails enum name, and Rails
		defines `name?`, `name!` and a `name` scope from it, so it must be a
		lower snake_case Ruby identifier and must be unique.
	**/
	static function enumValueNames(enumType:AbstractType, field:Field):Array<String> {
		var names:Array<String> = [];
		var owners = new Map<String, String>();
		var impl = enumType.impl == null ? null : enumType.impl.get();
		if (impl != null) {
			for (value in impl.statics.get()) {
				if (!value.meta.has(":enum") || !value.meta.has(":impl")) {
					continue;
				}
				var label = enumType.name + "." + value.name;
				var name = constantString(value.expr());
				if (name == null) {
					UserCode.fail("@:railsEnum " + field.name + ": " + label + " must have a String literal value.", value.pos);
				}
				if (!~/^[a-z_][a-z0-9_]*$/.match(name)) {
					UserCode.fail("@:railsEnum "
						+ field.name
						+ ": "
						+ label
						+ " has the value \""
						+ name
						+
						"\", which is not a valid Rails enum name. Use lower snake_case, for example \"in_review\". To store a different value in the column, keep the name and add @:railsEnum({values: {...}}).",
						value.pos);
				}
				if (owners.exists(name)) {
					UserCode.fail("@:railsEnum "
						+ field.name
						+ ": "
						+ enumType.name
						+ "."
						+ owners.get(name)
						+ " and "
						+ label
						+ " both have the value \""
						+ name
						+ "\". Rails enum names must be unique. Give each value its own String.",
						value.pos);
				}
				owners.set(name, value.name);
				names.push(name);
			}
		}
		if (names.length == 0) {
			UserCode.fail("@:railsEnum "
				+ field.name
				+ ": "
				+ enumType.name
				+ " declares no values. Add at least one, for example `var Member = \"member\";`.",
				field.pos);
		}
		return names;
	}

	/** Unwraps the implicit cast that Haxe puts around an enum abstract value. **/
	static function constantString(expr:Null<TypedExpr>):Null<String> {
		if (expr == null) {
			return null;
		}
		return switch (expr.expr) {
			case TConst(TString(value)): value;
			case TCast(inner, _) | TParenthesis(inner) | TMeta(_, inner): constantString(inner);
			case _: null;
		}
	}

	/** The inferred mapping: each name is stored as itself in a string column. **/
	static function identityMapping(names:Array<String>, pos:Position):Array<ObjectField> {
		return [for (name in names) {field: name, expr: {expr: EConst(CString(name)), pos: pos}}];
	}

	/**
		Checks `values: {name: stored, ...}` against the enum abstract.

		The two sets of names must be equal, and no two names may share one
		stored value. The result follows the declaration order of the abstract.
	**/
	static function checkedExplicitMapping(valuesExpr:Expr, names:Array<String>, typeName:String):Array<ObjectField> {
		var entries = switch (valuesExpr.expr) {
			case EObjectDecl(entries): entries;
			case _:
				UserCode.fail("@:railsEnum option values must be an object that maps each "
					+ typeName
					+ " value to its stored value, for example {low: 0, high: 1}.",
					valuesExpr.pos);
		}
		var byName = new Map<String, ObjectField>();
		var nameByStored = new Map<String, String>();
		var kind = "";
		for (entry in entries) {
			if (names.indexOf(entry.field) < 0) {
				UserCode.fail("@:railsEnum values names " + entry.field + ", which is not a value of " + typeName + "."
					+ RubyNameSuggestions.hint(entry.field, names) + " " + typeName + " has: " + names.join(", ") + ".",
					entry.expr.pos);
			}
			if (byName.exists(entry.field)) {
				UserCode.fail("@:railsEnum values lists " + entry.field + " twice.", entry.expr.pos);
			}
			var stored = switch (entry.expr.expr) {
				case EConst(CString(value, _)): "String:" + value;
				case EConst(CInt(value, _)): "Int:" + value;
				case _:
					UserCode.fail("@:railsEnum values entry " + entry.field + " must be a String or Int literal.", entry.expr.pos);
			}
			var entryKind = stored.substr(0, stored.indexOf(":"));
			if (kind == "") {
				kind = entryKind;
			} else if (kind != entryKind) {
				UserCode.fail("@:railsEnum values must all use the same literal type.", entry.expr.pos);
			}
			if (nameByStored.exists(stored)) {
				UserCode.fail("@:railsEnum values stores " + nameByStored.get(stored) + " and " + entry.field
					+ " as the same value. Each name needs its own stored value.",
					entry.expr.pos);
			}
			nameByStored.set(stored, entry.field);
			byName.set(entry.field, entry);
		}
		var missing = [for (name in names) if (!byName.exists(name)) name];
		if (missing.length > 0) {
			UserCode.fail("@:railsEnum values has no entry for "
				+ missing.join(", ")
				+ ". Every value of "
				+ typeName
				+ " needs a stored value, or Rails would reject it at run time.",
				valuesExpr.pos);
		}
		return [for (name in names) {field: name, expr: byName.get(name).expr}];
	}

	static function mappingKind(mapping:Array<ObjectField>):String {
		return ModelMacro.isIntExpr(mapping[0].expr) ? "Int" : "String";
	}

	/**
		Aligns the field's `@:railsColumn` with the stored values.

		The compiler derives a column type from the Haxe field type, and it does
		not know that `Role` is stored as a string. So the stored kind is written
		into `dbType` unless the user set one. A `defaultValue` is a database
		default, so it must be one of the stored values.
	**/
	static function applyColumnContract(field:Field, mapping:Array<ObjectField>, storedKind:String, typeName:String):Void {
		for (meta in field.meta) {
			if (meta.name != ":railsColumn") {
				continue;
			}
			if (meta.params == null) {
				meta.params = [];
			}
			if (meta.params.length == 0) {
				meta.params.push({expr: EObjectDecl([]), pos: meta.pos});
			}
			switch (meta.params[0].expr) {
				case EObjectDecl(options):
					var hasDbType = false;
					for (option in options) {
						if (option.field == "dbType") {
							hasDbType = true;
						}
						if (option.field == "defaultValue") {
							validateDefault(field, option.expr, mapping, storedKind, typeName);
						}
					}
					if (!hasDbType) {
						options.push({field: "dbType", expr: {expr: EConst(CString(storedKind == "Int" ? "integer" : "string")), pos: meta.pos}});
					}
				case _:
			}
		}
	}

	static function validateDefault(field:Field, expr:Expr, mapping:Array<ObjectField>, storedKind:String, typeName:String):Void {
		var stored = [for (entry in mapping) literalText(entry.expr)];
		var isRightKind = storedKind == "Int" ? ModelMacro.isIntExpr(expr) : ModelMacro.isStringExpr(expr);
		if (!isRightKind || stored.indexOf(literalText(expr)) < 0) {
			UserCode.fail("@:railsColumn defaultValue for "
				+ field.name
				+ " must be one of the stored "
				+ typeName
				+ " values: "
				+ stored.join(", ")
				+ ".",
				expr.pos);
		}
	}

	static function literalText(expr:Expr):String {
		return switch (expr.expr) {
			case EConst(CString(value, _)): "\"" + value + "\"";
			case EConst(CInt(value, _)): value;
			case _: "";
		}
	}
}
#end
