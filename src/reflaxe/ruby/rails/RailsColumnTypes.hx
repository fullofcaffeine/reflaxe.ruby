package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import rails.macros.QueryRefs;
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

	`RailsColumnChecks` reports a column that a migration would write wrongly.
	This class reports nothing, so a macro that runs while Haxe types code, such
	as `asJson`, can also use it.
**/
class RailsColumnTypes {
	/** The column types of each database that Rails supports. **/
	public static final COMMON = [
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

	/** The options of a model column. `valueCode` prints a metadata literal as Ruby. **/
	public static function info(field:ClassField, valueCode:Expr->String):RailsColumnInfo {
		var dbType = metadataStringLiteral(option(field, "dbType") ?? macro null);
		var defaultValue = option(field, "defaultValue");
		return {
			rubyName: RubyNaming.toMethodName(field.name),
			railsType: dbType == null ? nameType(field.type) ?? derive(field.type) : RubyNaming.toMethodName(dbType),
			// `RailsColumnChecks` reports a type that allows null in another way.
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

	/** The column type that the name of the Haxe type spells, or null. This is the rule of the releases before `derive`. **/
	public static function nameType(type:Type):Null<String> {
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
	public static function derive(type:Type):Null<String> {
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

	public static function option(field:ClassField, name:String):Null<Expr> {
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
