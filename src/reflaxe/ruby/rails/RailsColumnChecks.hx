package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import rails.macros.QueryRefs;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.compiler.RubyTypeSnapshots;

/**
	Reports a model column that a migration would write wrongly: RHX2054, an
	error, when there is no type for it, and RHX2055, a warning, when the
	migration ran in earlier releases with another meaning than its Haxe code
	has. `RailsColumnTypes` reads the column.
**/
class RailsColumnChecks {
	/** Makes the warnings (RHX2055) errors. **/
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_model_columns";

	/** The other column types that hold the value of a derived type. **/
	static final ALSO_HOLDS = [
		"string" => ["text"],
		"integer" => ["bigint"],
		"float" => ["decimal", "numeric"],
		"datetime" => ["timestamp", "timestamptz"],
		"json" => ["jsonb"]
	];

	/**
		Reports what a migration would write wrongly for the column of `field`.
		Call it for each column that a migration writes. `usesType` is false for
		the key of an association: `t.references` has the type of the other `id`.
	**/
	public static function check(model:ClassType, field:ClassField, info:RailsColumnInfo, usesType:Bool = true):Void {
		var column = model.name + "." + field.name;
		var type = TypeTools.toString(field.type);
		if (usesType && info.railsType == null) {
			Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MODEL_COLUMN_DATABASE_TYPE)
				+ '@:railsColumn $column has the type $type, and RailsHx does not know its column type in the database.'
				+ ' Write it, for example @:railsColumn({dbType: "string"}).',
				field.pos);
			return;
		}
		var byName = info.dbType == null && RailsColumnTypes.nameType(field.type) != null;
		// The migration of such a column always failed, so its other mistakes can be errors.
		var isNew = usesType && info.dbType == null && !byName;
		var derived = RailsColumnTypes.derive(field.type);
		if (usesType && byName && derived != info.railsType && !(ALSO_HOLDS[derived] ?? []).contains(info.railsType)) {
			var name = info.railsType;
			var place = RailsColumnTypes.COMMON.contains(name) ? "" : " Only some databases have this type.";
			var other = derived == null ? "another type" : '@:railsColumn({dbType: "$derived"}), which holds the value of $type';
			report('@:railsColumn $column names no dbType, so the name of its type $type makes it a "$name" column.$place Write $other, or dbType: "$name" to keep this column.',
				field.pos, false);
		}
		if (RailsColumnTypes.option(field, "nullable") == null && !info.nullable && QueryRefs.isNullable(field.type)) {
			report('@:railsColumn $column is a NOT NULL column, but its type $type allows null. Write @:railsColumn({nullable: true}), or nullable: false to keep the column.',
				field.pos, isNew);
		}
		var takesScale = ["decimal", "numeric"].contains(info.railsType);
		var takesPrecision = takesScale || ["datetime", "timestamp", "time"].contains(info.railsType);
		if (usesType
			&& RailsColumnTypes.COMMON.contains(info.railsType)
			&& ((info.scale != null && !takesScale) || (info.precision != null && !takesPrecision))) {
			var name = info.railsType;
			report('@:railsColumn $column has the type "$name", and the database ignores precision and scale for it. Write dbType: "decimal" to store exact digits.',
				(RailsColumnTypes.option(field, "precision") ?? RailsColumnTypes.option(field, "scale")).pos, false);
		}
		checkDefault(column, field, isNew);
	}

	/** Reports a default that Rails would not read as the value of the Haxe type. **/
	static function checkDefault(column:String, field:ClassField, isNew:Bool):Void {
		var value = RailsColumnTypes.option(field, "defaultValue");
		if (value == null) {
			return;
		}
		var problem = if (!isLiteral(value)) {
			"is not a literal, so the migration writes nil for it. Write the stored value, for example \"open\", 0 or \"{}\".";
		} else if (field.meta.has(":railsEnum")) {
			// `ModelEnumMacro` checks it: the column can store other values than the names.
			null;
		} else {
			var values = enumValues(QueryRefs.withoutNull(field.type));
			var text = haxe.macro.ExprTools.toString(value);
			values == null
			|| text == "null" || values.contains(literalKey(value)) ? null : text
				+ " is not a value of "
				+ TypeTools.toString(field.type)
				+ ". Its values are "
				+ [for (known in values) known.substr(known.indexOf(":") + 1)].join(", ") + ".";
		}
		if (problem == null) {
			return;
		}
		report("@:railsColumn " + column + " defaultValue " + problem, value.pos, isNew);
	}

	static function report(detail:String, pos:Position, isError:Bool):Void {
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MODEL_COLUMN_MIGRATION) + detail;
		if (isError || Context.defined(STRICT_DEFINE)) {
			Context.error(message, pos);
		} else {
			Context.warning(message + " Define " + STRICT_DEFINE + " to make this an error.", pos);
		}
	}

	/** The values of an enum abstract as `literalKey` spells them, or null for another type and for a value that is not a literal. **/
	static function enumValues(type:Type):Null<Array<String>> {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.get() => declaration, _) if (declaration.meta.has(":enum") && declaration.impl != null):
				var values:Array<String> = [];
				for (value in RubyTypeSnapshots.classOf(declaration.impl).statics.get()) {
					if (value.meta.has(":enum")) {
						switch (typedLiteral(value.expr())) {
							case TString(text): values.push("String:" + quoted(text));
							case TInt(number): values.push("Int:" + number);
							case _: return null;
						}
					}
				}
				values;
			case _: null;
		}
	}

	static function typedLiteral(expr:Null<TypedExpr>):Null<TConstant> {
		return switch (expr?.expr) {
			case TConst(value): value;
			case TCast(inner, _) | TParenthesis(inner) | TMeta(_, inner): typedLiteral(inner);
			case _: null;
		}
	}

	static function literalKey(value:Expr):Null<String> {
		return switch (value.expr) {
			case EConst(CString(text, _)): "String:" + quoted(text);
			case EConst(CInt(number, _)): "Int:" + number;
			case _: null;
		}
	}

	static function quoted(text:String):String {
		return '"' + text + '"';
	}

	/** The values that the metadata printer writes as Ruby. It writes `nil` for other code. **/
	static function isLiteral(value:Expr):Bool {
		return switch (value.expr) {
			case EConst(CIdent(name)): ["true", "false", "null"].contains(name);
			case EConst(_): true;
			case EArrayDecl(values): Lambda.foreach(values, isLiteral);
			case EObjectDecl(fields): Lambda.foreach(fields, field -> isLiteral(field.expr));
			case _: false;
		}
	}
}
#end
