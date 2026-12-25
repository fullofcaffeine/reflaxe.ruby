package rails.cache;

#if macro
import haxe.macro.Context;
import haxe.macro.Type;

using haxe.macro.Tools;

/**
	Which types survive `Marshal`, and the digest of their shape. See `CacheKey`.
**/
class CacheValues {
	/** Why a value of `type` cannot be in the cache, or null. **/
	public static function problem(type:Type):Null<String> {
		if (type.match(TAbstract(_.toString() => "Null", _)) || Context.follow(type, true).match(TAbstract(_.toString() => "Null", _))) {
			return
				"A cached value cannot be null: Rails would store the null, and `read` could not tell it from a missing entry. Use a structure with a nullable field.";
		}
		return visit(type, "The value", []);
	}

	/** Eight characters that change with the fields of a structure or the constructors of an enum, or null for a type that has neither. **/
	public static function digest(type:Type):Null<String> {
		var shape = new StringBuf();
		return write(type, shape, []) ? haxe.crypto.Md5.encode(shape.toString()).substr(0, 8) : null;
	}

	static function visit(type:Type, place:String, seen:Array<String>):Null<String> {
		return switch (Context.follow(type)) {
			case TInst(_.toString() => "String", _): null;
			case TInst(_.toString() => "Array", [item]): visit(item, place, seen);
			case TInst(_.get() => found, _):
				place
				+ " has the class "
				+ found.name
				+
				". A class instance comes back without the changes that the class got since, and a model comes back with old columns. Cache a structure of the fields that you need, or the id.";
			case TAbstract(_.toString() => "Int" | "Float" | "Bool", _): null;
			case TAbstract(_.toString() => "Null", [inner]): visit(inner, place, seen);
			case TAbstract(_.toString() => "haxe.ds.Map", [key, value]):
				Context.follow(key)
					.match(TInst(_.toString() => "String",
						_) | TAbstract(_.toString() => "Int", _)) ? visit(value, place, seen) : place + " is a map whose keys are not String or Int.";
			case TAbstract(ref, params) if (!ref.get().meta.has(":coreType")):
				once(ref.toString(), seen, () -> visit(ref.get().type.applyTypeParameters(ref.get().params, params), place, seen));
			case TAnonymous(_.get() => shape):
				firstOf([
					for (field in shape.fields)
						() -> visit(field.type, "The field `" + field.name + "`", seen)
				]);
			case TEnum(ref, params):
				once(ref.toString(), seen, () -> firstOf([
					for (constructor in ref.get().constructs)
						for (argument in arguments(constructor.type))
							() -> visit(argument.t.applyTypeParameters(ref.get().params, params), "`" + constructor.name + "(" + argument.name + ")`", seen)
				]));
			case TFun(_, _): place + " is a function. Ruby cannot store it.";
			case TDynamic(_): place + " is Dynamic, so nothing proves that Ruby can store it. Give it a type.";
			case _: place + " has the type " + type.toString() + ", which RailsHx does not know as a cached value.";
		}
	}

	static function write(type:Type, shape:StringBuf, seen:Array<String>):Bool {
		return switch (Context.follow(type)) {
			case TInst(_, params) | TAbstract(_.toString() => "Null" | "haxe.ds.Map", params):
				shape.add(type.toString() + "<");
				var found = false;
				for (param in params) {
					found = write(param, shape, seen) || found;
				}
				shape.add(">");
				found;
			case TAbstract(ref, params) if (!ref.get().meta.has(":coreType")):
				write(ref.get().type.applyTypeParameters(ref.get().params, params), shape, seen);
			case TAnonymous(_.get() => anonymous):
				var fields = anonymous.fields.copy();
				fields.sort((left, right) -> Reflect.compare(left.name, right.name));
				shape.add("{");
				for (field in fields) {
					shape.add(field.name + ":");
					write(field.type, shape, seen);
				}
				shape.add("}");
				true;
			case TEnum(ref, params):
				shape.add(ref.toString());
				if (!seen.contains(ref.toString())) {
					seen.push(ref.toString());
					for (name in ref.get().names) {
						shape.add("|" + name);
						for (argument in arguments(ref.get().constructs.get(name).type)) {
							write(argument.t.applyTypeParameters(ref.get().params, params), shape, seen);
						}
					}
				}
				true;
			case other:
				shape.add(other.toString());
				false;
		}
	}

	static function arguments(constructor:Type):Array<{name:String, opt:Bool, t:Type}> {
		return switch (constructor) {
			case TFun(args, _): args;
			case _: [];
		}
	}

	static function once(name:String, seen:Array<String>, visit:() -> Null<String>):Null<String> {
		if (seen.contains(name)) {
			return null;
		}
		seen.push(name);
		return visit();
	}

	static function firstOf(checks:Array<() -> Null<String>>):Null<String> {
		for (check in checks) {
			var found = check();
			if (found != null) {
				return found;
			}
		}
		return null;
	}
}
#end
