package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Expr.MetadataEntry;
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

	So is the value of a structure method (`var f = runner.run;`) in a program
	with an object literal that can be the structure (`RubyFunctionCalls`): the
	literal is a Hash, and `runner.method(:run)` would raise NameError.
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
			case FClosure(null, field) if (RubyFunctionCalls.fitsLiteral(target.t, field.get().name)): true;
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
		- a function type: `HXRuby.function_field` gives the function that a data
		  member holds, and else the method, not run;
		- a declared method, a function type of a reader that gives a function (see
		  `readerOf`), or a member of an untyped value: `HXRuby.reflect_field`.
		  RubyValueReads finds the untyped members whose value the code needs, and
		  they use `HXRuby.attribute_field` or `HXRuby.function_field`.

		The four agree on every value that Haxe code can make.
	**/
	public static function reader(access:FieldAccess, type:Type):RubyRuntimeHelper {
		return switch (access) {
			case FAnon(_.get().kind => FVar(_, _)): readerOf(type);
			case _: RubyRuntimeHelper.ReflectField;
		}
	}

	/** Marks the read half of a compound assignment. Haxe source cannot spell a name with spaces. **/
	static inline final COMPOUND_READ = "rubyhx compound read";

	/**
		The left operand of `lhs op= rhs`, marked when it is a field that `reader`
		selects a helper for. The operand reaches the lowering of the operator as
		an ordinary expression, and RubyCompiler reads the marked field with
		`RubyPlaceLowering.currentValue`.
	**/
	public static function compoundRead(lhs:TypedExpr):TypedExpr {
		return switch (lhs.expr) {
			case TField(_, FAnon(_) | FDynamic(_)):
				{expr: TMeta({name: COMPOUND_READ, params: [], pos: lhs.pos}, lhs), t: lhs.t, pos: lhs.pos};
			case _: lhs;
		}
	}

	/**
		The right side of `lhs = rhs`, with the read half of a compound assignment
		marked. Haxe types two compound forms on an untyped field as a plain
		assignment: `d.name += "!"` is `d.name = Std.string(d.name) + "!"`, and
		`d.name ??= value` is `d.name = if (d.name != null) d.name else value`.

		The read that Haxe makes there has the source position of the target. A
		read that the author wrote has another position and stays a plain read, so
		`d.save = d.save` still keeps the method and does not run it.
	**/
	public static function compoundValue(lhs:TypedExpr, rhs:TypedExpr):TypedExpr {
		return switch (lhs.expr) {
			case TField(_, FAnon(_) | FDynamic(_)): markRepeatedRead(lhs, rhs);
			case _: rhs;
		}
	}

	/** Marks `target` where the two forms above read it, and nowhere else. **/
	static function markRepeatedRead(target:TypedExpr, value:TypedExpr):TypedExpr {
		function rebuilt(expr:TypedExprDef):TypedExpr {
			return {expr: expr, t: value.t, pos: value.pos};
		}
		return switch (value.expr) {
			case TField(_, _) if (Std.string(value.pos) == Std.string(target.pos)):
				compoundRead(value);
			case TBinop(op = (OpAdd | OpNotEq), left, right):
				var marked = markRepeatedRead(target, left);
				marked == left ? value : rebuilt(TBinop(op, marked, right));
			case TCall(callee, [argument]):
				var marked = markRepeatedRead(target, argument);
				marked == argument ? value : rebuilt(TCall(callee, [marked]));
			case TIf(condition, present, absent):
				var marked = markRepeatedRead(target, condition);
				marked == condition ? value : rebuilt(TIf(marked, markRepeatedRead(target, present), absent));
			case TParenthesis(inner):
				var marked = markRepeatedRead(target, inner);
				marked == inner ? value : rebuilt(TParenthesis(marked));
			case TCast(inner, null):
				var marked = markRepeatedRead(target, inner);
				marked == inner ? value : rebuilt(TCast(marked, null));
			case _:
				value;
		}
	}

	public static function isCompoundRead(meta:MetadataEntry):Bool {
		return meta.name == COMPOUND_READ;
	}

	/**
		Reports a type whose values are never functions, as far as the static type
		can tell. `Void` has no value.
	**/
	public static function holdsOnlyValues(type:Type):Bool {
		return !isVoid(type) && readerOf(type) == RubyRuntimeHelper.ValueField;
	}

	static function isVoid(type:Type):Bool {
		return TypeTools.follow(type).match(TAbstract(_.toString() => "Void", _));
	}

	/**
		The helper that gives a member of a Ruby object as a value of `type`.

		A `Void->Dynamic` or a `Void->(Int->Int)` can be the Ruby reader itself,
		whose result is then the function: `options.handler()(4)`. It stays the
		method.
	**/
	public static function readerOf(type:Type):RubyRuntimeHelper {
		return switch (TypeTools.followWithAbstracts(type)) {
			case TFun([], result) if (!isVoid(result) && !holdsOnlyValues(result)): RubyRuntimeHelper.ReflectField;
			case TFun(_, _): RubyRuntimeHelper.FunctionField;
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
