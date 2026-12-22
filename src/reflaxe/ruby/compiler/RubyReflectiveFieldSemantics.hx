package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;

/**
	Classifies field reads and calls that need Haxe's Dynamic lookup semantics.

	RubyCompiler supplies the separate native-Array decision because array
	methods have their own lowering owner. Everything else reached through
	`Dynamic` must be read as a value first: anonymous objects are Ruby Hashes,
	while Haxe-owned objects expose bound Ruby Method values through reflection.

	A structure type that a String or an Array value can have (see
	`holdsCoreValue`) is read the same way. Its value can be a String, an
	Array, a Hash, or an object, and only `HXRuby.reflect_field` gives the Haxe
	member of each: `o.toString()` on a `{function toString():String;}` that
	holds a String is `HXRuby.reflect_field(o, "toString").call`, where
	`o.to_string()` would raise NoMethodError.
**/
class RubyReflectiveFieldSemantics {
	/** The Haxe members of a String: the names that `string_member` in `runtime/hxruby/core.rb` reads. **/
	static final STRING_MEMBERS = [
		"length",
		"charAt",
		"charCodeAt",
		"indexOf",
		"lastIndexOf",
		"split",
		"substr",
		"substring",
		"toLowerCase",
		"toString",
		"toUpperCase"
	];

	/** The Haxe members of an Array: the names that `array_member` in `runtime/hxruby/core.rb` reads. **/
	static final ARRAY_MEMBERS = [
		"length",
		"concat",
		"contains",
		"copy",
		"filter",
		"indexOf",
		"insert",
		"iterator",
		"join",
		"keyValueIterator",
		"lastIndexOf",
		"map",
		"pop",
		"push",
		"remove",
		"resize",
		"reverse",
		"shift",
		"slice",
		"sort",
		"splice",
		"toString",
		"unshift"
	];

	/**
		Reports a field that is read through the hxruby reflection helpers.

		A member of an untyped value (`FDynamic`) is always one. The Array
		lowering claims a call of the one untyped member whose helper takes any
		value (`keyValueIterator`), and that call is lowered before this question
		is asked; read as a value, it looks at the value as every other untyped
		member does. `toString()` is such a lookup too: its value decides, as on
		the interpreter, so null, a number, a Bool, and an object or structure
		without `toString` fail.
	**/
	public static function isReflective(target:TypedExpr, access:FieldAccess, isArrayReceiver:Bool):Bool {
		return switch (access) {
			case FDynamic(_): true;
			case _ if (isArrayReceiver): false;
			case FAnon(_) | FClosure(_, _): isDynamic(target) || holdsCoreValue(target.t);
			case FInstance(_, _, _) | FStatic(_, _) | FEnum(_, _): false;
		}
	}

	/**
		Reports a structure type whose value can be a String or an Array: every
		field of the structure is a member of String, or every field is a member
		of Array, as in `{function toString():String;}` or
		`{function push(x:Int):Int;}`.

		Ruby String and Array do not define the Haxe names, and some Haxe members
		mean something else in Ruby (`push` gives the Array, not its length), so a
		call or a method value of such a structure looks at the value. Field types
		are not compared, which only makes more structures reflective.
	**/
	public static function holdsCoreValue(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]):
				holdsCoreValue(inner);
			case TAnonymous(anonRef) if (anonRef.get().status.match(AClosed | AOpened | AConst | AExtend(_))): var names = [
					for (field in anonRef.get().fields)
						field.name
				]; names.length > 0 && (allIn(names, STRING_MEMBERS) || allIn(names, ARRAY_MEMBERS));
			case _:
				false;
		}
	}

	static function allIn(names:Array<String>, members:Array<String>):Bool {
		for (name in names) {
			if (!members.contains(name)) {
				return false;
			}
		}
		return true;
	}

	/**
		The hxruby helper that reads a field whose Ruby receiver is not known.

		A structure type also accepts a Ruby object (a Struct, an ActiveRecord
		model, any extern class), and every member of a Ruby object is a method.
		`HXRuby.reflect_field` gives a function value for it. That is right for a
		field of function type and for an untyped member, and wrong for a
		`{name:String}`, so the static type of the field selects the helper:

		- a type that is no function: `HXRuby.value_field` gives the value;
		- a type that a function can have (Dynamic, an abstract over Dynamic, a
		  type parameter): `HXRuby.attribute_field` gives the value of a member
		  that Ruby declares as data, and never runs another method;
		- a function type, or a member of an untyped value: `HXRuby.reflect_field`.

		The three agree on every value that Haxe code can make.
	**/
	public static function reader(access:FieldAccess, type:Type):RubyRuntimeHelper {
		return access.match(FAnon(_)) ? readerOf(type) : RubyRuntimeHelper.ReflectField;
	}

	static function readerOf(type:Type):RubyRuntimeHelper {
		return switch (TypeTools.followWithAbstracts(type)) {
			case TFun(_, _): RubyRuntimeHelper.ReflectField;
			case TDynamic(_) | TMono(_): RubyRuntimeHelper.AttributeField;
			case TInst(_.get().kind => KTypeParameter(_), _): RubyRuntimeHelper.AttributeField;
			case _: RubyRuntimeHelper.ValueField;
		}
	}

	/**
		Reports whether a called field stores a function value and is not a method.

		A `var` field of function type holds a Ruby callable: an instance or static
		variable holds a lambda behind an attribute reader, and a field of an
		anonymous structure is a Hash entry. `receiver.field(args)` would pass the
		arguments to the reader or look for a method on the Hash, so the caller
		must read the field value and use `.call(args)`.
	**/
	public static function holdsFunctionValue(access:FieldAccess):Bool {
		return switch (access) {
			case FInstance(_, _, field) | FStatic(_, field) | FAnon(field):
				switch (field.get().kind) {
					case FVar(_, _): true;
					case FMethod(_): false;
				}
			case FClosure(_, _) | FDynamic(_) | FEnum(_, _):
				false;
		}
	}

	static function isDynamic(expression:TypedExpr):Bool {
		return RubyDynamicValueSemantics.isDynamicType(expression.t);
	}
}
#end
