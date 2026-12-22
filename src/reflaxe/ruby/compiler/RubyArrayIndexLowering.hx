package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.ds.ObjectMap;
import haxe.macro.Context;
import haxe.macro.Expr.Binop;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.data.ClassFuncData;
import reflaxe.data.ClassVarData;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;

/** Builds a compiler-selected hxruby call and records its runtime use. **/
typedef RubyArrayIndexRuntime = (helper:RubyRuntimeHelper, args:Array<RubyExpr>) -> RubyExpr;

/**
	Owns `array[index]` reads and writes where Haxe and Ruby disagree: a
	negative index.

	Ruby counts a negative index from the end of the Array. Haxe gives null for
	such a read and refuses such a write (`Negative array index: -1`). Both Ruby
	profiles keep the Haxe result, because the Ruby result is a wrong value that
	no error reports.

	The generated Ruby stays `array[index]` when this service can prove that the
	index is not negative:

	- a literal, a length, or sums and products of non-negative values,
	- a local that only ever holds such values, for example a loop counter, and
	- a local that is never reassigned and that the code already compared with
	  a constant on the way to the access (`if (i < 0) return;`, `if (i >= 0)`).

	Otherwise a read becomes `index < 0 ? nil : array[index]` when both parts
	are plain names, or `HXRuby.array_get(array, index)`; a write guards its
	index with `HXRuby.array_write_index(index)`. A Dynamic receiver can hold
	a Ruby Hash, so it is passed to the helper too. A target that is a member of
	an untyped value (`d.items[0]`) is read as a value first
	(RubyReflectiveFieldSemantics.receiver).

	The proof needs every write to a local, so the compiler passes each class
	body to `observeClass` before it lowers the class. A local or an access that
	was never observed is treated as possibly negative.
**/
class RubyArrayIndexLowering {
	/** Local id to the values written to it; a null entry is a write of unknown sign. **/
	static final writes:Map<Int, Array<Null<TypedExpr>>> = [];

	/** Locals that get a value after their declaration or binding. **/
	static final reassigned:Map<Int, Bool> = [];

	/** Locals observed since the last proof. **/
	static var pending:Array<Int> = [];

	/** Locals proved to hold only non-negative values. **/
	static final nonNegativeLocals:Map<Int, Bool> = [];

	/**
		Index node to the locals that a condition on the way to that node found
		to be >= 0. The node identity is the key, so only the typed tree that was
		observed gets the benefit.
	**/
	static var checkedLocals:ObjectMap<TypedExpr, Array<Int>> = new ObjectMap();

	/**
		The target and index of a guarded write when it was the last access
		lowered. `array[index] op= value` lowers the same typed nodes as a write
		and then as a read; the write guard runs first in Ruby, so that read
		needs no guard of its own. Any other access clears the pair.
	**/
	static var guardedWrite:Null<{target:TypedExpr, index:TypedExpr}> = null;

	/** Names a compiler local that is free in the method being lowered. **/
	static var allocateLocal:Null<String->String> = null;

	static var resetRegistered = false;

	/**
		Records every local write and index check in the bodies of one class.

		`allocate` is the compiler's name allocator. `write` uses it for the
		local that holds a Dynamic receiver.
	**/
	public static function observeClass(varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>, allocate:String->String):Void {
		allocateLocal = allocate;
		#if macro
		// Macro statics outlive one build on a compilation server; typed nodes
		// of a finished build must not stay reachable from here.
		if (!resetRegistered) {
			resetRegistered = true;
			Context.onAfterGenerate(reset);
		}
		#end
		for (field in funcFields) {
			if (field.expr != null) {
				observe(field.expr, []);
			}
		}
		for (field in varFields) {
			var initial = field.field.expr();
			if (initial != null) {
				observe(initial, []);
			}
		}
	}

	/** Lowers a read of `target[index]`. **/
	public static function read(target:TypedExpr, index:TypedExpr, compileExpr:TypedExpr->RubyExpr, runtime:RubyArrayIndexRuntime):RubyExpr {
		var kind = receiverKind(target);
		var lowerTarget = () -> compileExpr(RubyReflectiveFieldSemantics.receiver(target));
		var followsGuardedWrite = guardedWrite != null && guardedWrite.target == target && guardedWrite.index == index;
		guardedWrite = null;
		if (kind == OtherReceiver || followsGuardedWrite || isSafeReadIndex(target, index)) {
			return RubyIndex(lowerTarget(), compileExpr(index));
		}
		if (kind == ArrayReceiver && isPlainName(target) && isPlainName(index)) {
			return RubyConditional(RubyBinary("<", compileExpr(index), RubyInt("0")), RubyNil, RubyIndex(lowerTarget(), compileExpr(index)));
		}
		return runtime(RubyRuntimeHelper.ArrayGet, [lowerTarget(), compileExpr(index)]);
	}

	/**
		Lowers `target[index]` as an assignment target.

		`raisingRuntime` must also record that the helper raises a Haxe value. A
		Dynamic receiver can hold a Ruby Hash, where a negative Integer is a
		plain key, so the helper gets the receiver too and checks its class.

		The helper call names the receiver a second time. A receiver that is
		free to evaluate twice is repeated (`h.d[HXRuby.array_write_index(i,
		h.d)]`). Any other Dynamic receiver is bound to a compiler local in the
		receiver position, which Ruby evaluates before the index. The allocator
		that `observeClass` received names that local.
	**/
	public static function write(target:TypedExpr, index:TypedExpr, compileExpr:TypedExpr->RubyExpr, raisingRuntime:RubyArrayIndexRuntime):RubyExpr {
		var kind = receiverKind(target);
		var lowerTarget = () -> compileExpr(RubyReflectiveFieldSemantics.receiver(target));
		if (kind == OtherReceiver || isNonNegative(index)) {
			guardedWrite = null;
			return RubyIndex(lowerTarget(), compileExpr(index));
		}
		var receiver = lowerTarget();
		var arguments = [compileExpr(index)];
		if (kind == DynamicReceiver) {
			if (isRepeatable(target)) {
				arguments.push(lowerTarget());
			} else {
				if (allocateLocal == null) {
					Context.error("Internal Ruby index lowering error: an index write was lowered before its class was observed.", target.pos);
					return RubyNil;
				}
				var bound = RubyLocal(allocateLocal("index_receiver"));
				receiver = RubyBinary("=", bound, receiver);
				arguments.push(bound);
			}
		}
		var lowered = RubyIndex(receiver, raisingRuntime(RubyRuntimeHelper.ArrayWriteIndex, arguments));
		// Set last: lowering the receiver can read another index.
		guardedWrite = {target: target, index: index};
		return lowered;
	}

	static function reset():Void {
		writes.clear();
		reassigned.clear();
		nonNegativeLocals.clear();
		pending = [];
		checkedLocals = new ObjectMap();
		guardedWrite = null;
		allocateLocal = null;
		resetRegistered = false;
	}

	/**
		Walks one typed body. `checked` holds the locals that a condition found
		to be >= 0 on every path to `expr`.
	**/
	static function observe(expr:TypedExpr, checked:Array<Int>):Void {
		observeWrite(expr);
		switch (expr.expr) {
			case TArray(target, index):
				// The typer can reuse one index node in two accesses; keep only
				// the checks that hold at both.
				var known = checkedLocals.get(index);
				checkedLocals.set(index, known == null ? checked : [for (id in known) if (checked.contains(id)) id]);
				observe(target, checked);
				observe(index, checked);
			case TBlock(statements):
				// `if (i < 0) return;` checks `i` for the rest of the block.
				var current = checked;
				for (statement in statements) {
					observe(statement, current);
					current = current.concat(checksAfter(statement));
				}
			case TIf(condition, thenExpr, elseExpr):
				observe(condition, checked);
				observe(thenExpr, checked.concat(checksWhen(condition, true)));
				if (elseExpr != null) {
					observe(elseExpr, checked.concat(checksWhen(condition, false)));
				}
			case TWhile(condition, body, true):
				observe(condition, checked);
				observe(body, checked.concat(checksWhen(condition, true)));
			case TBinop(OpBoolAnd, left, right):
				observe(left, checked);
				observe(right, checked.concat(checksWhen(left, true)));
			case TBinop(OpBoolOr, left, right):
				observe(left, checked);
				observe(right, checked.concat(checksWhen(left, false)));
			case _:
				TypedExprTools.iter(expr, child -> observe(child, checked));
		}
	}

	static function observeWrite(expr:TypedExpr):Void {
		switch (expr.expr) {
			// A declaration without a value holds null, which is not a negative
			// index: Ruby raises for `array[nil]`. Its value comes later.
			case TVar(v, null):
				recorded(v);
				reassigned.set(v.id, true);
			case TVar(v, init):
				record(v, init);
			case TBinop(OpAssign, {expr: TLocal(v)}, value):
				record(v, value);
				reassigned.set(v.id, true);
			// `v op= value` stays non-negative for these operators when `v` and
			// `value` are. `v` is covered by its other writes.
			case TBinop(OpAssignOp(OpAdd | OpMult | OpMod), {expr: TLocal(v)}, value):
				record(v, value);
				reassigned.set(v.id, true);
			case TBinop(OpAssignOp(_), {expr: TLocal(v)}, _) | TUnop(OpDecrement, _, {expr: TLocal(v)}):
				record(v, null);
				reassigned.set(v.id, true);
			case TUnop(OpIncrement, _, {expr: TLocal(v)}):
				reassigned.set(v.id, true);
			case TFunction(fn):
				for (arg in fn.args) {
					record(arg.v, null);
				}
			case TFor(v, {expr: TBinop(OpInterval, first, _)}, _):
				record(v, first);
			case TFor(v, _, _):
				record(v, null);
			case TTry(_, catches):
				for (handler in catches) {
					record(handler.v, null);
				}
			case _:
		}
	}

	static function record(v:TVar, value:Null<TypedExpr>):Void {
		recorded(v).push(value);
	}

	static function recorded(v:TVar):Array<Null<TypedExpr>> {
		var known = writes.get(v.id);
		if (known == null) {
			known = [];
			writes.set(v.id, known);
			pending.push(v.id);
		}
		return known;
	}

	/** Locals that are >= 0 after `statement` because its other path left the block. **/
	static function checksAfter(statement:TypedExpr):Array<Int> {
		return switch (unwrap(statement).expr) {
			case TIf(condition, thenExpr, elseExpr): var checks = alwaysExits(thenExpr) ? checksWhen(condition,
					false) : []; elseExpr != null && alwaysExits(elseExpr) ? checks.concat(checksWhen(condition, true)) : checks;
			case _: [];
		}
	}

	static function alwaysExits(expr:TypedExpr):Bool {
		return switch (unwrap(expr).expr) {
			case TReturn(_) | TThrow(_) | TBreak | TContinue: true;
			case TBlock(statements): statements.length > 0 && alwaysExits(statements[statements.length - 1]);
			case _: false;
		}
	}

	/** Locals that are >= 0 when `condition` has the value `outcome`. **/
	static function checksWhen(condition:TypedExpr, outcome:Bool):Array<Int> {
		return switch (unwrap(condition).expr) {
			case TUnop(OpNot, _, inner): checksWhen(inner, !outcome);
			case TBinop(OpBoolAnd, left, right) if (outcome): checksWhen(left, true).concat(checksWhen(right, true));
			case TBinop(OpBoolOr, left, right) if (!outcome): checksWhen(left, false).concat(checksWhen(right, false));
			case TBinop(op, left, right):
				switch [unwrap(left).expr, unwrap(right).expr] {
					case [TLocal(v), TConst(TInt(bound))]: provesNonNegative(op, bound, outcome) ? [v.id] : [];
					case [TConst(TInt(bound)), TLocal(v)]: provesNonNegative(mirrored(op), bound, outcome) ? [v.id] : [];
					case _: [];
				}
			case _: [];
		}
	}

	/** True when `local op bound` having the value `outcome` means `local >= 0`. **/
	static function provesNonNegative(op:Binop, bound:Int, outcome:Bool):Bool {
		return switch (op) {
			case OpGte | OpEq: outcome && bound >= 0;
			case OpGt: outcome && bound >= -1;
			case OpLt | OpNotEq: !outcome && bound >= 0;
			case OpLte: !outcome && bound >= -1;
			case _: false;
		}
	}

	/** The operator of `local op bound` for a condition written `bound op local`. **/
	static function mirrored(op:Binop):Binop {
		return switch (op) {
			case OpGt: OpLt;
			case OpGte: OpLte;
			case OpLt: OpGt;
			case OpLte: OpGte;
			case _: op;
		}
	}

	/**
		Proves the pending locals together.

		Loop counters refer to each other (`var i = _g++`), so the proof starts
		from "every pending local is non-negative" and removes each local with a
		write that is not, until nothing changes.
	**/
	static function prove():Void {
		if (pending.length == 0) {
			return;
		}
		var candidates = pending;
		pending = [];
		for (id in candidates) {
			nonNegativeLocals.set(id, true);
		}
		var changed = true;
		while (changed) {
			changed = false;
			for (id in candidates) {
				if (nonNegativeLocals.get(id) == true && !allWritesNonNegative(id)) {
					nonNegativeLocals.set(id, false);
					changed = true;
				}
			}
		}
	}

	static function allWritesNonNegative(id:Int):Bool {
		for (value in writes.get(id)) {
			if (value == null || !isNonNegativeValue(value, [])) {
				return false;
			}
		}
		return true;
	}

	static function isNonNegative(index:TypedExpr):Bool {
		prove();
		return isNonNegativeValue(index, checkedLocals.get(index) ?? []);
	}

	static function isNonNegativeValue(expr:TypedExpr, checked:Array<Int>):Bool {
		return switch (expr.expr) {
			case TConst(TInt(value)): value >= 0;
			// A check holds for good only when the local keeps its value.
			case TLocal(v): nonNegativeLocals.get(v.id) == true || (checked.contains(v.id) && reassigned.get(v.id) != true);
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): isNonNegativeValue(inner, checked);
			case TField(owner, access): isLengthRead(owner, access);
			case TEnumIndex(_): true;
			// Ruby Integer does not overflow, so a sum or product of two
			// non-negative values cannot wrap to a negative one. `%` needs both
			// sides: ruby_first keeps Ruby's floor modulo, which takes the sign
			// of the divisor.
			case TBinop(OpAdd | OpMult | OpMod, left, right): isNonNegativeValue(left, checked) && isNonNegativeValue(right, checked);
			case TBinop(OpAnd, left, right): isNonNegativeValue(left, checked) || isNonNegativeValue(right, checked);
			case TBinop(OpUShr, _, _): true;
			case TUnop(OpIncrement, _, inner): isNonNegativeValue(inner, checked);
			case TIf(_, thenExpr, elseExpr) if (elseExpr != null): isNonNegativeValue(thenExpr, checked) && isNonNegativeValue(elseExpr, checked);
			case _: false;
		}
	}

	/**
		True when plain Ruby indexing already gives the Haxe result.

		`array[array.length - 1]` is the one negative case that agrees: the
		index is -1 only for an empty Array, where Ruby gives nil as well.
	**/
	static function isSafeReadIndex(target:TypedExpr, index:TypedExpr):Bool {
		if (isNonNegative(index)) {
			return true;
		}
		return switch (unwrap(index).expr) {
			case TBinop(OpSub, {expr: TField(owner, access)}, {expr: TConst(TInt(1))}): isLengthRead(owner,
					access) && isSameName(unwrap(owner), unwrap(target));
			case _: false;
		}
	}

	static function isLengthRead(owner:TypedExpr, access:FieldAccess):Bool {
		var name = switch (access) {
			case FInstance(_, _, field): field.get().name;
			case _: null;
		}
		return name == "length" && switch (Context.followWithAbstracts(owner.t)) {
			case TInst(classRef, _): isCoreClass(classRef.get(), "Array") || isCoreClass(classRef.get(), "String");
			case _: false;
		}}

	static function receiverKind(target:TypedExpr):RubyIndexReceiver {
		return switch (Context.followWithAbstracts(target.t)) {
			case TInst(classRef, _) if (isCoreClass(classRef.get(), "Array")): ArrayReceiver;
			case TDynamic(_): DynamicReceiver;
			case _: OtherReceiver;
		}
	}

	static function isCoreClass(classType:ClassType, name:String):Bool {
		return classType.pack.length == 0 && classType.name == name;
	}

	/** True for a local or a plain `this.field` variable: free to evaluate twice. **/
	static function isPlainName(expr:TypedExpr):Bool {
		return switch (unwrap(expr).expr) {
			case TLocal(_): true;
			case TField({expr: TConst(TThis)}, FInstance(_, _, field)):
				switch (field.get().kind) {
					case FVar(AccNormal | AccNo, _): true;
					case _: false;
				}
			case _: false;
		}
	}

	/**
		True when evaluating `expr` again has no visible effect: a local, `this`,
		a constant, or a plain variable or element read of those. A property
		with a getter and a call answer false.
	**/
	static function isRepeatable(expr:TypedExpr):Bool {
		return switch (unwrap(expr).expr) {
			case TLocal(_) | TConst(_): true;
			case TField(owner, FInstance(_, _, field)): isPlainVariable(field.get()) && isRepeatable(owner);
			case TField(_, FStatic(_, field)): isPlainVariable(field.get());
			case TField(owner, FAnon(_) | FDynamic(_)): isRepeatable(owner);
			case TArray(owner, index): isRepeatable(owner) && isRepeatable(index);
			case _: false;
		}
	}

	static function isPlainVariable(field:ClassField):Bool {
		return switch (field.kind) {
			case FVar(AccNormal | AccNo, _): true;
			case _: false;
		}
	}

	static function isSameName(left:TypedExpr, right:TypedExpr):Bool {
		return switch [left.expr, right.expr] {
			case [TLocal(a), TLocal(b)]: a.id == b.id;
			case [
				TField({expr: TConst(TThis)}, FInstance(_, _, a)),
				TField({expr: TConst(TThis)}, FInstance(_, _, b))
			]:
				a.get().name == b.get().name;
			case _: false;
		}
	}

	static function unwrap(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): unwrap(inner);
			case _: expr;
		}
	}
}

/** What the static type says about the value that is indexed. **/
private enum RubyIndexReceiver {
	ArrayReceiver;
	DynamicReceiver;
	OtherReceiver;
}
#end
