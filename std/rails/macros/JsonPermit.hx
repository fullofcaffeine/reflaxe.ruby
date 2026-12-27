package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.macros.TypingWarnings;

/**
	The permit filters for the objects in the array of a JSON column.

	Why: `permit(steps: {})` accepts an object and `permit(steps: [])` a list of
	plain values. Rails has no filter for an array of objects with any keys, so it
	drops that array and reports nothing. It needs the keys: `permit(steps: [:title])`.

	An object that holds objects of its own type has no fixed list either.

	How: the Haxe type of the column gives the keys, for example
	`Array<{title:String, tags:Array<String>}>`. A JSON value keeps the Haxe names of
	its keys, so each filter is exact.

	Boundary: a type without keys, such as `Array<Dynamic>`, gives warning RHX2058.
	An object or a `Dynamic` column gives none: only the author knows that it holds
	an array of objects.
**/
class JsonPermit {
	/** Makes RHX2058 an error. **/
	static inline final STRICT_DEFINE = "reflaxe_ruby_strict_nested_json";

	/** The filters for the array elements of the column, or an empty list. `name` is the request key. **/
	public static function rowFilters(name:String, column:String, type:Type, pos:Position):Array<Expr> {
		var element = elementOf(type);
		if (element == null || isPlain(element)) {
			return [];
		}
		var keys = objectKeys(element, []);
		if (keys != null) {
			return [macro rails.action_controller.PermitSpec.nested($v{name}, $a{keys})];
		}
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.PARAMS_JSON_ROWS)
			+ "Rails drops an array of objects or arrays in "
			+ column
			+ " here. A permit list must name the keys of each object, and "
			+ TypeTools.toString(type)
			+ " has no fixed list of keys. Give the elements a structure type, for example Array<{title:String}>.";
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, pos);
		}
		TypingWarnings.warn(message + " Define " + STRICT_DEFINE + " to make this an error.", pos);
		return [];
	}

	/**
		The type of the value of `key` in `type`, an object or an array of objects,
		or null when no key has exactly this name. `font_size` is not `fontSize`: it
		is another key of the JSON value.
	**/
	public static function valueType(type:Type, key:String):Null<Type> {
		return switch (Context.followWithAbstracts(elementOf(type) ?? type)) {
			case TAnonymous(_.get().fields => fields): Lambda.find(fields, field -> field.name == key)?.type;
			case _: null;
		}
	}

	/** The filters for the keys of an object, or null when the type does not list them. `outer` has the types around it. **/
	static function objectKeys(type:Type, outer:Array<String>):Null<Array<Expr>> {
		var name = TypeTools.toString(type);
		return switch (Context.followWithAbstracts(type)) {
			case TAnonymous(_.get().fields => fields) if (fields.length > 0 && !outer.contains(name)):
				var filters:Array<Expr> = [];
				for (field in fields) {
					var nested = keyFilters(field.name, field.type, outer.concat([name]));
					if (nested == null) {
						return null;
					}
					filters = filters.concat(nested);
				}
				filters;
			case _: null;
		}
	}

	static function keyFilters(name:String, type:Type, outer:Array<String>):Null<Array<Expr>> {
		if (isPlain(type)) {
			return [macro rails.action_controller.PermitSpec.field($v{name}, true)];
		}
		var element = elementOf(type);
		if (element == null) {
			// An object. Rails keeps each value in it. A value of another type, such as `Dynamic`, can also be plain or a list.
			var object = macro rails.action_controller.PermitSpec.object($v{name}, true);
			return Context.followWithAbstracts(type).match(TAnonymous(_)) ? [object] : [
				macro rails.action_controller.PermitSpec.field($v{name}, true),
				object,
				macro rails.action_controller.PermitSpec.nested($v{name}, [], true)
			];
		}
		var keys = isPlain(element) ? [] : objectKeys(element, outer);
		return keys == null ? null : [macro rails.action_controller.PermitSpec.nested($v{name}, $a{keys}, true)];
	}

	static function elementOf(type:Type):Null<Type> {
		return switch (Context.followWithAbstracts(type)) {
			case TInst(_.get() => {pack: [], name: "Array"}, [element]): element;
			case _: null;
		}
	}

	/** True for a value that Rails permits by its name alone. **/
	public static function isPlain(type:Type):Bool {
		return switch (Context.followWithAbstracts(type)) {
			case TInst(_.get() => {pack: [], name: "String"}, _) | TAbstract(_.get() => {pack: [], name: "Int" | "Float" | "Bool"}, _): true;
			case _: false;
		}
	}
}
#end
