package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Binop;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

/**
	Proves that a Haxe `Int` expression holds a Ruby Integer, so that Ruby
	`to_s` gives its Haxe text (docs/profiles.md, "Text Of Values").

	`HXRuby.stringify` gives the Haxe text of every value, and for an Integer
	it returns `to_s`. The static type `Int` does not prove an Integer: Haxe
	lets a `Null<Int>` or a Dynamic value into an `Int` without a check
	(docs/profiles.md, "Null And Basic Types"). Such an `Int` can be `nil`,
	whose Haxe text is `null` and whose `to_s` is empty, or a Float such as
	`2.0`, whose Haxe text is `2`.

	The proof is structural. An expression of type `Int` or `haxe.Int32` (also
	behind `Null`) is proven when it is one of these:

	- an integer literal;
	- `+ - * % & | ^ << >> >>>`, unary `-` and `~`, `++` and `--`, or
	  `cond ? a : b`, when every operand is proven. Ruby Integer arithmetic
	  gives an Integer, and so do the `haxe.Int32` wrap, the shift lowering, and
	  the remainder helper of `portable`;
	- parentheses, metadata, a block of one expression, or an unchecked cast to
	  `Int`, `haxe.Int32`, or an untyped type, of a proven value. A ternary and
	  these wrappers are proven whatever their own static type is, because the
	  value is that of a branch or of the inner expression: the argument of an
	  inlined function with a Dynamic parameter is such a cast;
	- `.length` of a String or an Array;
	- `Std.int`, `Math.floor`, `Math.ceil`, or `Math.round`, whose Ruby forms
	  (`to_i`, `floor`, `ceil`) give an Integer for every argument they accept;
	- a local whose initial value and every later write are proven; or
	- in `ruby_first` only, a call of an extern method whose declared return
	  type is `Int` (not `Null<Int>` and not a type parameter). The extern
	  states the Ruby contract, and Ruby code prints such a result with `to_s`.
	  `portable` keeps the helper, so a `nil` from an extern still prints `null`.
	  A variable of an extern class is not trusted: a Ruby attribute is often
	  `nil` until it is set.

	Only the text conversion changes. The expression is lowered and evaluated
	as before, so an error such as `nil + 1` stays the same. An operation is
	proven only when its operands are, because Ruby arithmetic on a Float gives
	a Float. Every other expression is not proven and keeps the helper: a
	parameter, a field, an array element, the result of a Haxe function, a read
	of a Dynamic value, a checked cast, and a cast of one of these.
**/
class RubyIntegerProof {
	/** Locals proven to hold an Integer, by the id of their typed variable. **/
	static var integerLocals:Map<Int, Bool> = [];

	/** Locals whose proof is decided, so a nested declaration is not walked again. **/
	static var decidedLocals:Map<Int, Bool> = [];

	/** True in `ruby_first`: a call of an extern method declared to return `Int` is proven. **/
	static var trustExternReturns = false;

	/** Clears request-local proofs; variable ids are only unique in one compilation. **/
	public static function reset(trustExterns:Bool):Void {
		integerLocals = [];
		decidedLocals = [];
		trustExternReturns = trustExterns;
	}

	/** Reports whether `expr` always holds a Ruby Integer when it has a value. **/
	public static function holdsInteger(expr:TypedExpr):Bool {
		return holds(expr, null);
	}

	/**
		Proves the `Int` locals of the block from the local that `statements[index]`
		declares.

		A local can only be written after its declaration and inside its block,
		closures included, so the rest of the block holds every write. The `Int`
		locals declared with a value there are proven together, because loop
		counters and accumulators refer to each other (`var i = g++`,
		`sum += i`). The proof starts from "every candidate holds an Integer" and
		removes each candidate that has a write that is not proven, until nothing
		changes. A candidate declared later in the block would get no stronger
		proof from its own declaration, because its own candidates are a part of
		these, so it is recorded as decided and not walked again.
	**/
	public static function declare(statements:Array<TypedExpr>, index:Int):Void {
		switch (statements[index].expr) {
			case TVar(variable, init) if (init != null && isIntegerType(variable.t) && !decidedLocals.exists(variable.id)):
				prove(statements.slice(index));
			case _:
		}
	}

	static function prove(scope:Array<TypedExpr>):Void {
		// Candidate ids in declaration order, and the same ids as a set.
		var candidates:Array<Int> = [];
		var declared:Map<Int, Bool> = [];
		// Every value written to a local, by variable id; null is a write that is not tracked.
		var writes:Map<Int, Array<Null<TypedExpr>>> = [];
		function write(id:Int, value:Null<TypedExpr>):Void {
			var known = writes.get(id);
			if (known == null) {
				writes.set(id, [value]);
			} else {
				known.push(value);
			}
		}
		function visit(expr:TypedExpr):Void {
			switch (expr.expr) {
				case TVar(variable, init) if (init != null && isIntegerType(variable.t)):
					if (!declared.exists(variable.id)) {
						declared.set(variable.id, true);
						candidates.push(variable.id);
					}
					write(variable.id, init);
				case TBinop(OpAssign, assigned(_) => variable, value) if (variable != null):
					write(variable.id, value);
				case TBinop(OpAssignOp(op), assigned(_) => variable, value) if (variable != null):
					write(variable.id, keepsInteger(op) ? value : null);
				// `++` and `--` keep an Integer, so they add no write to check.
				case _:
			}
			TypedExprTools.iter(expr, visit);
		}
		for (statement in scope) {
			visit(statement);
		}
		var assumed:Map<Int, Bool> = [for (id in candidates) id => true];
		var changed = true;
		while (changed) {
			changed = false;
			for (id in candidates) {
				if (assumed.exists(id) && !allHold(writes.get(id), assumed)) {
					assumed.remove(id);
					changed = true;
				}
			}
		}
		for (id in candidates) {
			decidedLocals.set(id, true);
			if (assumed.exists(id)) {
				integerLocals.set(id, true);
			}
		}
	}

	static function allHold(values:Array<Null<TypedExpr>>, assumed:Map<Int, Bool>):Bool {
		for (value in values) {
			if (value == null || !holds(value, assumed)) {
				return false;
			}
		}
		return true;
	}

	/** The local that an assignment writes, through parentheses and metadata. **/
	static function assigned(target:TypedExpr):Null<TVar> {
		return switch (target.expr) {
			case TLocal(variable): variable;
			case TParenthesis(inner) | TMeta(_, inner): assigned(inner);
			case _: null;
		}
	}

	/** The compound assignments that keep an Integer when the assigned value is one. **/
	static function keepsInteger(op:Binop):Bool {
		return switch (op) {
			case OpAdd | OpSub | OpMult | OpMod | OpAnd | OpOr | OpXor | OpShl | OpShr | OpUShr: true;
			case _: false;
		}
	}

	/**
		The integer literal that `expr` is, also through the wrappers that
		`keptValue` looks through, or null. `Std.string` of such a literal is its
		text at compile time, as for a bare literal.
	**/
	public static function literal(expr:TypedExpr):Null<Int> {
		return switch (expr.expr) {
			case TConst(TInt(value)): value;
			case _:
				var inner = keptValue(expr);
				inner == null ? null : literal(inner);
		}
	}

	/**
		The inner expression whose value `expr` is unchanged, whatever the static
		type of `expr`: parentheses, metadata, a block of one expression (Haxe
		types a parenthesized ternary inside a ternary as one), and an unchecked
		`TCast` to `Int`, `haxe.Int32`, or an untyped type. The argument of an
		inlined function with a Dynamic parameter, such as `ruby.Prelude.puts(7)`,
		is such a cast. A checked cast is not looked through, and neither is an
		unchecked cast to another type, so no other conversion can change the
		value unseen. The `haxe.Int32` wrap of an Integer is an Integer.
	**/
	static function keptValue(expr:TypedExpr):Null<TypedExpr> {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TBlock([inner]): inner;
			case TCast(inner, null) if (isIntegerType(expr.t) || isUntypedType(expr.t)): inner;
			case _: null;
		}
	}

	/** `assumed` holds the candidates of a proof that is not finished. **/
	static function holds(expr:TypedExpr, assumed:Null<Map<Int, Bool>>):Bool {
		var kept = keptValue(expr);
		if (kept != null) {
			return holds(kept, assumed);
		}
		switch (expr.expr) {
			// The value is that of one branch, so their proof holds whatever static
			// type the whole has: as an argument of `Sys.println`, `cond ? 1 : 2`
			// gets the untyped parameter type.
			case TIf(_, whenTrue, whenFalse) if (whenFalse != null):
				return all([whenTrue, whenFalse], assumed);
			case _:
		}
		if (!isIntegerType(expr.t)) {
			return false;
		}
		return switch (expr.expr) {
			case TConst(TInt(_)):
				true;
			case TLocal(variable): integerLocals.exists(variable.id) || (assumed?.exists(variable.id) ?? false);
			case TUnop(OpNeg | OpNegBits | OpIncrement | OpDecrement, _, inner):
				holds(inner, assumed);
			// `/` is not here: its Haxe result is a Float.
			case TBinop(OpAdd | OpSub | OpMult | OpMod | OpAnd | OpOr | OpXor | OpShl | OpShr | OpUShr, left, right):
				all([left, right], assumed);
			case TField(_, FInstance(owner, _, field)):
				isLength(owner.get(), field.get().name);
			case TCall({expr: TField(_, FStatic(owner, field))}, _) if (isIntegerProducer(owner.get(), field.get().name)):
				true;
			case TCall({expr: TField(_, FInstance(owner, _, field) | FStatic(owner, field))}, _):
				isTrustedExternCall(owner.get(), field.get());
			case _:
				false;
		}
	}

	static function all(values:Array<TypedExpr>, assumed:Null<Map<Int, Bool>>):Bool {
		for (value in values) {
			if (!holds(value, assumed)) {
				return false;
			}
		}
		return true;
	}

	/** `ruby_first` only: a method of an extern class whose declared return type is `Int`. **/
	static function isTrustedExternCall(owner:ClassType, field:ClassField):Bool {
		return trustExternReturns && owner.isExtern && declaresInt(field.type);
	}

	/** Core static calls whose Ruby form gives an Integer for every argument it accepts. **/
	static function isIntegerProducer(owner:ClassType, field:String):Bool {
		if (owner.pack.length != 0) {
			return false;
		}
		return switch (owner.name) {
			case "Std": field == "int";
			case "Math": field == "floor" || field == "ceil" || field == "round";
			case _: false;
		}
	}

	/** True for a method whose declared return type is `Int` itself, also through a typedef. **/
	static function declaresInt(fieldType:Type):Bool {
		return switch (fieldType) {
			case TFun(_, result): isPlainInt(result);
			case TLazy(_): declaresInt(Context.follow(fieldType, true));
			case _: false;
		}
	}

	static function isPlainInt(type:Type):Bool {
		return switch (type) {
			case TAbstract(_.toString() => "Int", []): true;
			// One step at a time: `Null<Int>` behind a typedef is not `Int`.
			case TType(_, _) | TLazy(_): isPlainInt(Context.follow(type, true));
			case _: false;
		}
	}

	/** Reports the type of an untyped value, also behind typedefs. **/
	static function isUntypedType(type:Null<Type>):Bool {
		return type != null && TypeTools.follow(type).match(TDynamic(_));
	}

	/** Reports `Int` or `haxe.Int32`, also behind typedefs and `Null`. **/
	static function isIntegerType(type:Null<Type>):Bool {
		if (type == null) {
			return false;
		}
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.toString() => "Int" | "haxe.Int32", []): true;
			case TAbstract(_.toString() => "Null", [inner]): isIntegerType(inner);
			case _: false;
		}
	}

	/** `.length` of a String or an Array: Ruby `String#length` and `Array#length`. **/
	static function isLength(owner:ClassType, field:String):Bool {
		return field == "length" && (isCoreClass(owner, "String") || isCoreClass(owner, "Array"));
	}

	static function isCoreClass(classType:ClassType, name:String):Bool {
		return classType.pack.length == 0 && classType.name == name;
	}
}
#end
