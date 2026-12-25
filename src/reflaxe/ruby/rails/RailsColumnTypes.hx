package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import rails.macros.QueryRefs;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.compiler.RubyMetadataLiterals.metadataStringLiteral;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyNaming;

/**
	Reads the `@:railsColumn` options of a model field, and gives the field the
	type of its database column.

	Why: a migration that lists `models` writes `t.<type> :<column>`. Rails does
	not know a type such as `card_state`, and the migration then fails when it
	runs. So the type comes from the value that the Haxe type holds: an enum
	abstract over `String` is a `string` column.

	How: `dbType` decides. Without it, `derive` reads through `Null`, typedefs
	and abstracts. Earlier releases used the name of the Haxe type itself:
	`typedef Decimal = Float` made a `decimal` column. A migration of an app
	must not change, so a name that is also a column type still decides
	(`nameType`), with a warning when that column cannot hold the value.

	`check` reports a column that a migration would write wrongly: RHX2054, an
	error, when there is no type for it, and RHX2055, a warning, when the
	migration ran in earlier releases with another meaning than its Haxe code
	has.
**/
class RailsColumnTypes {
	/** Makes the warnings (RHX2055) errors. **/
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_model_columns";

	/** The column types of each database that Rails supports. **/
	static final COMMON = [
		"string",
		"text",
		"integer",
		"bigint",
		"float",
		"decimal",
		"numeric",
		"boolean",
		"date",
		"datetime",
		"timestamp",
		"time",
		"binary",
		"blob",
		"json"
	];

	/** The column types that only PostgreSQL or only MySQL has. **/
	static final ONE_DATABASE = [
		"bigserial",
		"bit",
		"bit_varying",
		"box",
		"cidr",
		"circle",
		"citext",
		"daterange",
		"hstore",
		"inet",
		"int4range",
		"int8range",
		"interval",
		"jsonb",
		"line",
		"longblob",
		"longtext",
		"lseg",
		"ltree",
		"macaddr",
		"mediumblob",
		"mediumtext",
		"money",
		"numrange",
		"oid",
		"path",
		"point",
		"polygon",
		"serial",
		"timestamptz",
		"tinyblob",
		"tinytext",
		"tsrange",
		"tstzrange",
		"tsvector",
		"unsigned_bigint",
		"unsigned_integer",
		"uuid",
		"xml"
	];

	/** The column types that the pgvector and PostGIS gems add. An app that has one of them could use its name in earlier releases. **/
	static final FROM_GEMS = [
		"geography",
		"geometry",
		"geometry_collection",
		"halfvec",
		"line_string",
		"multi_line_string",
		"multi_point",
		"multi_polygon",
		"sparsevec",
		"st_point",
		"st_polygon",
		"vector"
	];

	/** The other column types that hold the value of a derived type. **/
	static final ALSO_HOLDS = [
		"string" => ["text"],
		"integer" => ["bigint"],
		"float" => ["decimal", "numeric"],
		"datetime" => ["timestamp", "timestamptz"],
		"json" => ["jsonb"]
	];

	/** The options of a model column. `valueCode` prints a metadata literal as Ruby. **/
	public static function info(field:ClassField, valueCode:Expr->String):RailsColumnInfo {
		var dbType = metadataStringLiteral(option(field, "dbType") ?? macro null);
		var defaultValue = option(field, "defaultValue");
		return {
			rubyName: RubyNaming.toMethodName(field.name),
			railsType: dbType == null ? nameType(field.type) ?? derive(field.type) : RubyNaming.toMethodName(dbType),
			// `check` reports a type that allows null in another way.
			nullable: bool(field, "nullable", isWrittenNull(field.type)),
			defaultValue: defaultValue == null ? null : valueCode(defaultValue),
			defaultText: defaultValue == null ? null : metadataStringLiteral(defaultValue),
			primaryKey: bool(field, "primaryKey", false),
			index: bool(field, "index", false),
			unique: bool(field, "unique", false),
			dbType: dbType == null ? null : RubyNaming.toMethodName(dbType),
			precision: int(field, "precision"),
			scale: int(field, "scale")
		};
	}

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
		var byName = info.dbType == null && nameType(field.type) != null;
		// The migration of such a column always failed, so its other mistakes can be errors.
		var isNew = usesType && info.dbType == null && !byName;
		var derived = derive(field.type);
		if (usesType && byName && derived != info.railsType && !(ALSO_HOLDS[derived] ?? []).contains(info.railsType)) {
			var name = info.railsType;
			var place = COMMON.contains(name) ? "" : " Only some databases have this type.";
			var other = derived == null ? "another type" : '@:railsColumn({dbType: "$derived"}), which holds the value of $type';
			report('@:railsColumn $column names no dbType, so the name of its type $type makes it a "$name" column.$place Write $other, or dbType: "$name" to keep this column.',
				field.pos, false);
		}
		if (option(field, "nullable") == null && !info.nullable && QueryRefs.isNullable(field.type)) {
			report('@:railsColumn $column is a NOT NULL column, but its type $type allows null. Write @:railsColumn({nullable: true}), or nullable: false to keep the column.',
				field.pos, isNew);
		}
		var takesScale = ["decimal", "numeric"].contains(info.railsType);
		var takesPrecision = takesScale || ["datetime", "timestamp", "time"].contains(info.railsType);
		if (usesType
			&& COMMON.contains(info.railsType)
			&& ((info.scale != null && !takesScale) || (info.precision != null && !takesPrecision))) {
			var name = info.railsType;
			report('@:railsColumn $column has the type "$name", and the database ignores precision and scale for it. Write dbType: "decimal" to store exact digits.',
				(option(field, "precision") ?? option(field, "scale")).pos, false);
		}
		checkDefault(column, field, isNew);
	}

	/** Reports a default that Rails would not read as the value of the Haxe type. **/
	static function checkDefault(column:String, field:ClassField, isNew:Bool):Void {
		var value = option(field, "defaultValue");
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

	/** The column type that the name of the Haxe type spells, or null. This is the rule of the releases before `derive`. **/
	static function nameType(type:Type):Null<String> {
		var name = switch (type) {
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): return nameType(inner);
			case TLazy(lazy): return nameType(lazy());
			case TInst(_.toString() => path, _) | TEnum(_.toString() => path, _) | TType(_.toString() => path, _) | TAbstract(_.toString() => path, _):
				path.split(".").pop();
			case _: return null;
		}
		var columnType = RubyNaming.toMethodName(name);
		return COMMON.contains(columnType) || ONE_DATABASE.contains(columnType) || FROM_GEMS.contains(columnType) ? columnType : null;
	}

	/** The column type for the value that `type` holds, or null when no column type is certain. **/
	static function derive(type:Type):Null<String> {
		return switch (type) {
			case TMono(ref) if (ref.get() != null): derive(ref.get());
			case TLazy(lazy): derive(lazy());
			case TType(_, _): derive(TypeTools.follow(type, true));
			case TAbstract(ref, params):
				switch (ref.toString()) {
					case "Null": derive(params[0]);
					case "Int" | "UInt": "integer";
					case "Float" | "Single": "float";
					case "Bool": "boolean";
					case _: var declaration = ref.get(); // `Any` and a wrapper of an unknown value say nothing about the value.
						declaration.meta.has(":coreType") || declaration.type.match(TDynamic(_)) ? null : derive(TypeTools.applyTypeParameters(declaration.type,
							declaration.params, params));
				}
			case TInst(ref, _):
				// The module is the Haxe name: `@:native` changes the name of the class.
				switch (RubyTypeSnapshots.classOf(ref).module) {
					case "String": "string";
					case "Date" | "ruby.Date": "date";
					case "ruby.Time" | "rails.active_support.TimeWithZone": "datetime";
					case "Array": "json";
					case _: null;
				}
			// The value of a JSON column.
			case TDynamic(_): "json";
			case TAnonymous(_.get() => {status: AClosed | AOpened | AConst | AExtend(_)}): "json";
			case _: null;
		}
	}

	/** Whether the field type is written as `Null<T>`. The rule of earlier releases, which did not read a typedef. **/
	static function isWrittenNull(type:Type):Bool {
		return switch (type) {
			case TAbstract(ref, _): ref.toString() == "Null";
			case TLazy(lazy): isWrittenNull(lazy());
			case _: false;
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

	static function option(field:ClassField, name:String):Null<Expr> {
		return switch (field.meta.extract(":railsColumn")[0]?.params) {
			case [{expr: EObjectDecl(options)}]: Lambda.find(options, option -> option.field == name)?.expr;
			case _: null;
		}
	}

	static function bool(field:ClassField, name:String, fallback:Bool):Bool {
		return switch (option(field, name)?.expr) {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _: fallback;
		}
	}

	static function int(field:ClassField, name:String):Null<Int> {
		return switch (option(field, name)?.expr) {
			case EConst(CInt(value, _)): Std.parseInt(value);
			case _: null;
		}
	}
}
#end
