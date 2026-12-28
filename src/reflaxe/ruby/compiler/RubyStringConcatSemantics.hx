package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;

/**
	Decides how each operand of a Haxe String `+` reaches Ruby `String#+`.

	Haxe concatenation never fails on a missing value: `"a" + null` is `"anull"`.
	Ruby `String#+` raises TypeError for nil. Haxe's `String` type also admits
	null, so the static type alone cannot prove that an operand holds a value.

	An operand is therefore lowered in one of three ways:

	- a String that is known to hold a value is used directly;
	- any other String is printed as `(operand || "null")`, which is plain Ruby
	  and needs no runtime helper; and
	- a value of another type, or one that comes from an untyped value
	  (`RubyDynamicValueSemantics.isDynamicOperand`), gets its Haxe text from
	  `stringify`: Ruby `to_s` for an `Int` that `RubyIntegerProof` proves to hold an Integer, and the
	  `HXRuby.stringify` helper otherwise.

	"Known to hold a value" is a structural proof only: a literal, the result of
	a concatenation, a core String-producing call, a ternary or an unchecked
	`TCast` of such values, or a local that is declared with such a value and
	never assigned anything else. Parameters, fields, and results of user
	functions are not proven, so they keep the fallback. `stringify` uses the
	same proof for `Std.string`, `Sys.print`, `Sys.println`, and `trace`.
**/
class RubyStringConcatSemantics {
	/** Locals proven to hold a String value, by the id of their typed variable. **/
	static var presentLocals:Map<Int, Bool> = [];

	/**
		Clears request-local proofs; variable ids are only unique in one
		compilation. `portable` selects the profile rule for the result of an
		extern call (`RubyIntegerProof`).
	**/
	public static function reset(portable:Bool):Void {
		presentLocals = [];
		RubyIntegerProof.reset(!portable);
	}

	/** Reports whether `lhs + rhs` is a String concatenation. **/
	public static function isConcat(lhs:TypedExpr, rhs:TypedExpr):Bool {
		return isStringType(lhs.t) || isStringType(rhs.t);
	}

	/** Lowers one operand of a String concatenation. `nullText` is the text of null: `null`, or nothing in a Rails view. **/
	public static function operand(expr:TypedExpr, compile:TypedExpr->RubyExpr, stringify:TypedExpr->RubyExpr, nullText:String = "null"):RubyExpr {
		// Haxe infers the type String for `o.id` in `"id: " + o.id` when `o` comes
		// from `haxe.Json.parse`, so the value can be a number.
		if (!isStringType(expr.t) || RubyDynamicValueSemantics.isDynamicOperand(expr)) {
			return stringify(expr);
		}
		return isPresent(expr) ? compile(expr) : RubyBinary("||", compile(expr), RubyString(nullText));
	}

	/**
		Lowers the Haxe text of `value`, for `Std.string`, an operand of a String
		concatenation that is not a String, and `Sys.print`/`Sys.println`.

		`helper` builds the `HXRuby.stringify` call, which gives the text of any
		value. The text of `null` and of an integer literal (also through an
		unchecked `TCast`, as `RubyIntegerProof.literal` reads it) is known here. An
		`Int` that `RubyIntegerProof` proves to hold an Integer is `value.to_s`,
		because Ruby `Integer#to_s` is its Haxe text. A String that is known to
		hold a value is its own text: the helper returns a Ruby String unchanged
		(the same object), so the value is used directly. Every other value,
		a String that can be null included, keeps the helper.
	**/
	public static function stringify(value:TypedExpr, compile:TypedExpr->RubyExpr, inTemplate:Bool, helper:RubyExpr->RubyExpr):RubyExpr {
		var literal = RubyIntegerProof.literal(value);
		if (literal != null) {
			return RubyString(Std.string(literal));
		}
		return switch (value.expr) {
			case TConst(TNull): RubyString(inTemplate ? "" : "null");
			case _ if (RubyIntegerProof.holdsInteger(value)): RubyMember(compile(value), "to_s");
			case _ if (isPresent(value)): compile(value);
			// RubySpecialCalls already converts Array.toString with stringify(receiver.to_ary).
			// Keep that call for the null receiver check. User methods can return null,
			// and templates have their own conversion rules.
			case TCall({expr: TField(_, FInstance(owner, _, field))}, [])
				if (!inTemplate
					&& owner.toString() == "Array"
					&& field.toString() == "toString"
					&& Context.defined("reflaxe_ruby_single_array_stringify")):
				compile(value);
			case _: helper(compile(value));
		}
	}

	/**
		Records whether the local declared by `statements[index]` always holds a
		String value.

		A block-scoped local can only be written by the statements that follow its
		declaration in the same block, closures included. The proof holds when the
		initial value and every later assigned value are themselves proven. An
		`Int` local gets its proof from `RubyIntegerProof` here too.
	**/
	public static function declare(statements:Array<TypedExpr>, index:Int):Void {
		RubyIntegerProof.declare(statements, index);
		switch (statements[index].expr) {
			case TVar(variable, init) if (init != null && isStringType(variable.t) && isPresent(init)):
				presentLocals.set(variable.id, true);
				for (later in index + 1...statements.length) {
					if (assignsUnproven(statements[later], variable.id)) {
						presentLocals.remove(variable.id);
						break;
					}
				}
			case _:
		}
	}

	static function assignsUnproven(expr:TypedExpr, variableId:Int):Bool {
		var found = false;
		function visit(current:TypedExpr):Void {
			if (found) {
				return;
			}
			switch (current.expr) {
				case TBinop(OpAssign, {expr: TLocal(target)}, value) if (target.id == variableId && !isPresent(value)):
					found = true;
				case _:
					TypedExprTools.iter(current, visit);
			}
		}
		visit(expr);
		return found;
	}

	static function isPresent(expr:TypedExpr):Bool {
		switch (expr.expr) {
			// The value is that of the inner expression or of one branch, so their
			// proof holds whatever static type the whole has: as an argument of
			// `Sys.println`, `cond ? "a" : "b"` gets the untyped parameter type.
			// Haxe types a parenthesized ternary inside a ternary as a block of one
			// expression.
			case TParenthesis(inner) | TMeta(_, inner) | TBlock([inner]):
				return isPresent(inner);
			// An unchecked `TCast` to String or to an untyped type keeps the value,
			// as in the argument of the inlined `ruby.Prelude.puts`. A `TCast` to
			// another type can change it: one to `haxe.Int32` wraps the value.
			case TCast(inner, null) if (isStringType(expr.t) || isUntypedType(expr.t)):
				return isPresent(inner);
			case TIf(_, whenTrue, whenFalse) if (whenFalse != null):
				return isPresent(whenTrue) && isPresent(whenFalse);
			case _:
		}
		// A value of another static type can hold anything at run time.
		if (!isStringType(expr.t)) {
			return false;
		}
		return switch (expr.expr) {
			case TConst(TString(_)):
				true;
			case TLocal(variable):
				presentLocals.exists(variable.id);
			// The expression has a String type, so `+` and `+=` are concatenations
			// here, and a concatenation always yields a String.
			case TBinop(OpAdd | OpAssignOp(OpAdd), _, _):
				true;
			case TBinop(OpAssign, _, value):
				isPresent(value);
			case TCall({expr: TField(_, FStatic(owner, field))}, _):
				isStringProducer(owner.get(), field.toString());
			case TCall({expr: TField(_, FInstance(owner, _, field))}, _): // Every String method that yields a String, and `Array.join`, yield a value.
				owner.get().pack.length == 0
				&& (owner.get().name == "String" || (owner.get().name == "Array" && field.toString() == "join"));
			case _:
				false;
		}
	}

	/**
		Core static calls whose String result is never null. `haxe.Log.formatOutput`
		returns `Std.string(v)` or a concatenation, so the text that `trace` prints
		holds a value.
	**/
	static function isStringProducer(owner:ClassType, field:String):Bool {
		return switch [owner.pack.join("."), owner.name] {
			case ["", "Std"]: field == "string";
			case ["", "String"]: field == "fromCharCode";
			case ["", "StringTools"]: true;
			case ["haxe", "Log"]: field == "formatOutput";
			case _: false;
		}
	}

	/**
		Reports whether Ruby `Array#join` gives the Haxe text for every element of
		`array` that holds a value: the static element type is `String`, `Int`,
		or `Bool`, whose Ruby `to_s` text is the Haxe text.

		`ruby_first` keeps `array.join(separator)` for these arrays. The one
		difference is a null element, which Ruby joins as empty text and Haxe as
		`null` (docs/profiles.md, "Text Of Values"). Every other element type
		(Float, a structure, an enum, a class, an untyped value, a type parameter) needs
		the runtime text rule in both profiles, because Ruby would print `1.0` or
		inspect text there.
	**/
	public static function joinKeepsRubyText(array:TypedExpr):Bool {
		return switch (TypeTools.follow(array.t)) {
			// `var o:{ids:Array<Int>} = Json.parse(text)`: `o.ids` can hold the Float 1.0.
			case _ if (RubyDynamicValueSemantics.isDynamic(array)): false;
			case TInst(_.toString() => "Array", [element]): isStringType(element) || isIntOrBoolType(element);
			case _: false;
		}
	}

	static function isIntOrBoolType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.toString() => "Null", [inner]): isIntOrBoolType(inner);
			case TAbstract(_.toString() => name, []): name == "Int" || name == "Bool";
			case _: false;
		}
	}

	/** Reports the type of an untyped value, also behind typedefs. **/
	static function isUntypedType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TDynamic(_): true;
			case _: false;
		}
	}

	/** Reports a `String` type, also behind typedefs and `Null<String>`. **/
	public static function isStringType(type:Null<Type>):Bool {
		if (type == null) {
			return false;
		}
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): classRef.toString() == "String";
			case TAbstract(abstractRef, [inner]) if (abstractRef.get().pack.length == 0 && abstractRef.get().name == "Null"):
				isStringType(inner);
			case _:
				false;
		}
	}
}
#end
