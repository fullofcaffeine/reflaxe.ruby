package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.compiler.RubyLocalNames.LocalNameScope;
import reflaxe.ruby.rails.RailsQueryJoinCheck;

/**
	The `RubyCompiler` entry points this service needs. They are passed in, so the
	dependency stays one-way.

	- `isArray` reports an expression whose static type is the Haxe `Array`.
	- `localName` names a Haxe local in the method being lowered.
	- `names` is the local name scope of that method; a block parameter is
	  named in it with `RubyLocalNames.blockParameter`.
	- `expr` lowers an expression in value position.
	- `statements` lowers a statement list.
**/
typedef RubyArrayLoopLowerer = {
	var isArray:TypedExpr->Bool;
	var localName:TVar->String;
	var names:Void->LocalNameScope;
	var expr:TypedExpr->RubyExpr;
	var statements:Array<TypedExpr>->Array<RubyStatement>;
}

/** The parts of one recognised loop over an Array or a Ruby `Enumerable`. **/
private typedef ArrayLoop = {
	/** The Array or `Enumerable` expression; Ruby evaluates it once, as the receiver. **/
	var source:TypedExpr;

	/** The loop variable, which becomes the block parameter. **/
	var variable:TVar;

	/** The whole loop body; statement 0 declares `variable`. **/
	var body:Array<TypedExpr>;

	/** The body after the element read and, for an Array, the index step. **/
	var rest:Array<TypedExpr>;
}

/** `var result = [];` and the loop that fills it with one value for each element. **/
private typedef ArrayCollect = {
	var result:TVar;
	var loop:ArrayLoop;

	/** The argument of the only `result.push(value)` in the loop body. **/
	var value:TypedExpr;
}

/**
	Owns the Ruby block form of a Haxe loop over an Array or over a Ruby
	`Enumerable` extern.

	Haxe rewrites `for (x in array)` before the compiler sees it. An array
	comprehension and the inline `Array.map` and `Array.filter` contain the same
	loop:

	```haxe
	{
		var _g = 0;
		var _g1 = array; // absent when `array` is a local
		while (_g < _g1.length) {
			var x = _g1[_g];
			++_g;
			// body
		}
	}
	```

	Lowered as written, that is a Ruby `while` with a counter and a copy of the
	array, which no Ruby author writes. `statement` recognises the shape and
	emits `array.each do |x| ... end`, or `result = array.map { |x| value }` when
	the loop only collects one value for each element into a new array.
	`mapValue` emits the same `map` for a used block, without the result local.

	The block form is used only when it runs the same steps as the `while`:

	- `Array#each` and `Array#map` read the length again before every pass and
	  read the element by index, exactly like the Haxe loop. A body that adds
	  to, removes from, or writes into the array therefore sees the same
	  elements in both forms.
	- The receiver is evaluated once, before the first pass, like `_g1`. When
	  Haxe reads a local directly, the `while` would follow a new array assigned
	  to that local. The block form is refused when the body assigns the local,
	  or when a closure captures it and so could assign it.
	- The body must not name the counter or the array copy. Haxe makes both, so
	  a body cannot name them; the check also keeps a hand-written loop of the
	  same shape correct.
	- `break` and `next` in a block end the loop and the pass, and `return`
	  leaves the enclosing method or lambda, as in a `while`. `map` collects the
	  value of `next` and has no element for `break`, so the `map` form refuses
	  a value that contains either.
	- A block parameter and a local first assigned in a block are new in every
	  pass, which is the Haxe scope of a loop body. A closure in the body
	  therefore needs no extra scaffolding (compare `RubyLoopLowering`).
	- The block parameter takes the plain Haxe name again after an earlier
	  block that had it has ended, but never shadows a local that the block
	  can see (`RubyLocalNames.blockParameter`).
	- A `null` array raises `NoMethodError` in both forms; only the method named
	  in the message changes (`each` in place of `length`).

	Every other loop keeps the `while` lowering. That includes a loop with a key
	(`for (i => x in array)`), a range, and the filter shape `if (cond)
	result.push(x)`: `Array#select` reads the element again after the condition
	runs, so a condition that changes the array would select another value.

	## A Ruby `Enumerable` extern

	A value that is not an Array but has `iterator()` reaches the compiler as an
	iterator loop:

	```haxe
	{
		var it = relation.iterator();
		while (it.hasNext()) {
			var x = it.next();
			// body
		}
	}
	```

	Lowered as written, that is `it = HXRuby.iterator(relation)` and a `while`
	over `has_next`/`next_`. When the class of `relation` is an extern marked
	`@:rubyEnumerable`, the same two entry points emit
	`relation.each do |x| ... end` and `relation.map { |x| value }`.

	- The marker is the author's statement that the Ruby value has `each`, and
	  that `each` visits the elements that `length` and `[index]` give, in that
	  order. `HXRuby.iterator` reads the value through `length` and `[index]`
	  when it has no Ruby `iterator` method, so both forms visit the same
	  elements. `rails.active_record.Relation` carries the marker: Rails sends
	  `length`, `[]`, `each` and `map` of a relation to its loaded records.
	- The receiver is evaluated once in both forms.
	- The body must not name the iterator. Haxe makes it, so a body cannot
	  name it; the check keeps a hand-written loop of the same shape correct.
	- `break`, `next`, `return` and the scope of the loop variable follow the
	  Array rules above.

	A loop over any other iterable keeps the `HXRuby.iterator` lowering.
**/
class RubyArrayLoopLowering {
	/** Bundles the compiler entry points; see `RubyArrayLoopLowerer`. **/
	public static function lowerer(isArray:TypedExpr->Bool, localName:TVar->String, names:Void->LocalNameScope, expr:TypedExpr->RubyExpr,
			statements:Array<TypedExpr>->Array<RubyStatement>):RubyArrayLoopLowerer {
		return {
			isArray: isArray,
			localName: localName,
			names: names,
			expr: expr,
			statements: statements
		};
	}

	/**
		Lowers `statements[index]` when it is part of an Array loop, or returns
		`null` so the caller lowers the statement in the ordinary way.

		A loop is several typed statements and one Ruby statement. The first
		typed statement gets the Ruby statement and the others get `RubyNoop`:

		- A list that is exactly one Array loop becomes
		  `array.each do |x| ... end`.
		- `var result = [];` followed by a loop that only calls
		  `result.push(value)` becomes `result = array.map { |x| value }`.
	**/
	public static function statement(statements:Array<TypedExpr>, index:Int, lowerer:RubyArrayLoopLowerer):Null<RubyStatement> {
		var loop = recognise(statements, lowerer.isArray);
		if (loop != null) {
			if (index > 0) {
				return RubyNoop;
			}
			var receiver = lowerer.expr(loop.source);
			return RubyExprStatement(block(loop, lowerer, parameter -> RubyCallableCall(receiver, "each", [], {
				args: [parameter],
				body: lowerer.statements(loop.rest)
			})));
		}
		if (index > 0 && collectAt(statements, index - 1, lowerer.isArray) != null) {
			return RubyNoop;
		}
		var collect = collectAt(statements, index, lowerer.isArray);
		if (collect == null) {
			return null;
		}
		var result = RubyLocal(lowerer.localName(collect.result));
		return RubyAssign(result, mapCall(collect, lowerer));
	}

	/**
		Lowers a used block that is exactly `{ var result = []; <collecting
		loop>; result; }` to `array.map { |x| value }`, so the result needs no
		name. Returns `null` for any other block.
	**/
	public static function mapValue(statements:Array<TypedExpr>, lowerer:RubyArrayLoopLowerer):Null<RubyExpr> {
		if (statements.length != 3) {
			return null;
		}
		var collect = collectAt(statements, 0, lowerer.isArray);
		return collect == null || !isLocal(statements[2], collect.result) ? null : mapCall(collect, lowerer);
	}

	static function mapCall(collect:ArrayCollect, lowerer:RubyArrayLoopLowerer):RubyExpr {
		var receiver = lowerer.expr(collect.loop.source);
		return block(collect.loop, lowerer, parameter -> {
			var body:Array<RubyStatement> = switch (lowerer.expr(collect.value)) {
				// A block yields its last statement, so `begin`/`end` adds nothing.
				case RubyBegin(inner): inner;
				case single: [RubyExprStatement(single)];
			}
			RubyCallableCall(receiver, "map", [], {args: [parameter], body: body});
		});
	}

	/**
		Recognises `var result = [];` at `index` followed by an Array loop whose
		body is only `result.push(value)`.

		`result` is new and empty when the loop starts and `value` must not name
		it, so nothing can read the partial result during the loop: `map` builds
		the same array. `map` collects the value of `next` and has no element
		for `break`, so a value that contains `break` or `continue` is refused.
	**/
	static function collectAt(statements:Array<TypedExpr>, index:Int, isArray:TypedExpr->Bool):Null<ArrayCollect> {
		if (index + 1 >= statements.length) {
			return null;
		}
		var result = switch (statements[index].expr) {
			case TVar(variable, {expr: TArrayDecl([])}): variable;
			case _: return null;
		}
		var loop = switch (statements[index + 1].expr) {
			case TBlock(inner): recognise(inner, isArray);
			case _: null;
		}
		if (loop == null || loop.rest.length != 1) {
			return null;
		}
		var value = switch (unwrap(loop.rest[0]).expr) {
			case TCall({expr: TField(receiver, access)}, [pushed]) if (isLocal(receiver, result) && isArray(receiver) && fieldName(access) == "push"): pushed;
			case _: return null;
		}
		if (mentions(value, result.id) || mentions(loop.source, result.id) || hasLoopControl(value)) {
			return null;
		}
		return {result: result, loop: loop, value: value};
	}

	/**
		Lowers the block of `loop` with `build`, which gets the name of the block
		parameter. The receiver is lowered before this, outside the block. The
		element read `var x = array[index]` is not lowered, so the facts that
		statement lowering records for a declaration are recorded here.
	**/
	static function block(loop:ArrayLoop, lowerer:RubyArrayLoopLowerer, build:String->RubyExpr):RubyExpr {
		RubyStringConcatSemantics.declare(loop.body, 0);
		RubyDynamicValueSemantics.declare(loop.body[0]);
		return RubyLocalNames.blockParameter(lowerer.names(), loop.variable, build);
	}

	static function recognise(statements:Array<TypedExpr>, isArray:TypedExpr->Bool):Null<ArrayLoop> {
		return recogniseIndexLoop(statements, isArray) ?? recogniseIteratorLoop(statements);
	}

	/**
		Recognises `var it = source.iterator(); while (it.hasNext()) { var x =
		it.next(); ... }` when the class of `source` is marked `@:rubyEnumerable`.
	**/
	static function recogniseIteratorLoop(statements:Array<TypedExpr>):Null<ArrayLoop> {
		if (statements.length != 2) {
			return null;
		}
		var iterator:TVar;
		var source:TypedExpr;
		switch (statements[0].expr) {
			case TVar(variable, {expr: TCall({expr: TField(receiver, access)}, [])}) if (fieldName(access) == "iterator" && isRubyEnumerable(receiver)):
				iterator = variable;
				source = receiver;
			case _:
				return null;
		}
		var body = switch (statements[1].expr) {
			case TWhile(condition, {expr: TBlock(inner)}, true) if (inner.length >= 1
				&& isIteratorCall(condition, iterator, "hasNext")): inner;
			case _: return null;
		}
		var variable = switch (body[0].expr) {
			case TVar(declared, init) if (init != null && isIteratorCall(init, iterator, "next")): declared;
			case _: return null;
		}
		var rest = body.slice(1);
		for (statement in rest) {
			if (mentions(statement, iterator.id)) {
				return null;
			}
		}
		RailsQueryJoinCheck.rows(source);
		return {
			source: source,
			variable: variable,
			body: body,
			rest: rest
		};
	}

	/** True for `iterator.method()` with no argument. **/
	static function isIteratorCall(expr:TypedExpr, iterator:TVar, method:String):Bool {
		return switch (unwrap(expr).expr) {
			case TCall({expr: TField(receiver, FAnon(field) | FInstance(_, _, field))}, []): isLocal(receiver, iterator) && field.get().name == method;
			case _: false;
		}
	}

	/**
		True when the static type of `expr` is a class marked `@:rubyEnumerable`,
		or a subclass of one. The marker is read from the type, so the compiler
		names no library; see `docs/compiler-metadata.md`.
	**/
	static function isRubyEnumerable(expr:TypedExpr):Bool {
		var current:Null<ClassType> = switch (TypeTools.follow(expr.t)) {
			case TInst(classRef, _): classRef.get();
			case _: null;
		}
		while (current != null) {
			if (current.meta.has(":rubyEnumerable")) {
				var entry = current.meta.extract(":rubyEnumerable")[0];
				if (!current.isExtern || entry.params.length > 0) {
					Context.error("@:rubyEnumerable marks an extern class whose Ruby value has `each`, and takes no arguments.", entry.pos);
				}
				return true;
			}
			current = current.superClass == null ? null : current.superClass.t.get();
		}
		return false;
	}

	static function recogniseIndexLoop(statements:Array<TypedExpr>, isArray:TypedExpr->Bool):Null<ArrayLoop> {
		if (statements.length != 2 && statements.length != 3) {
			return null;
		}
		var index = switch (statements[0].expr) {
			case TVar(variable, {expr: TConst(TInt(0))}): variable;
			case _: return null;
		}
		var copy:Null<TVar> = null;
		var copied:Null<TypedExpr> = null;
		if (statements.length == 3) {
			switch (statements[1].expr) {
				case TVar(variable, init) if (init != null):
					copy = variable;
					copied = init;
				case _:
					return null;
			}
		}
		var condition:TypedExpr;
		var body:Array<TypedExpr>;
		switch (statements[statements.length - 1].expr) {
			case TWhile(cond, {expr: TBlock(inner)}, true) if (inner.length >= 2):
				condition = cond;
				body = inner;
			case _:
				return null;
		}
		// `index < array.length`
		var array:TypedExpr = switch (unwrap(condition).expr) {
			case TBinop(OpLt, left, {expr: TField(receiver, access)}) if (isLocal(left, index) && fieldName(access) == "length"): receiver;
			case _: return null;
		}
		var arrayLocal = switch (array.expr) {
			case TLocal(variable): variable;
			case _: return null;
		}
		if (!isArray(array) || (copy != null && copy.id != arrayLocal.id)) {
			return null;
		}
		// `var x = array[index];`
		var variable = switch (body[0].expr) {
			case TVar(declared, {expr: TArray(target, position)}) if (isLocal(target, arrayLocal) && isLocal(position, index)): declared;
			case _: return null;
		}
		// `++index;`
		switch (body[1].expr) {
			case TUnop(OpIncrement, _, stepped) if (isLocal(stepped, index)):
			case _:
				return null;
		}
		var rest = body.slice(2);
		for (statement in rest) {
			if (mentions(statement, index.id)) {
				return null;
			}
			if (copy != null ? mentions(statement, copy.id) : assigns(statement, arrayLocal)) {
				return null;
			}
		}
		if (copy == null && arrayLocal.capture) {
			return null;
		}
		return {
			source: copied == null ? array : copied,
			variable: variable,
			body: body,
			rest: rest
		};
	}

	static function unwrap(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner): unwrap(inner);
			case _: expr;
		}
	}

	static function isLocal(expr:TypedExpr, variable:TVar):Bool {
		return switch (unwrap(expr).expr) {
			case TLocal(read): read.id == variable.id;
			case _: false;
		}
	}

	static function fieldName(access:FieldAccess):Null<String> {
		return switch (access) {
			case FInstance(_, _, field): field.get().name;
			case _: null;
		}
	}

	/** True when `expr` reads or writes the local, in a nested function too. **/
	static function mentions(expr:TypedExpr, variableId:Int):Bool {
		var found = false;
		function visit(current:TypedExpr):Void {
			if (found) {
				return;
			}
			switch (current.expr) {
				case TLocal(read) if (read.id == variableId):
					found = true;
				case _:
					TypedExprTools.iter(current, visit);
			}
		}
		visit(expr);
		return found;
	}

	/** True when `expr` gives the local a new value. **/
	static function assigns(expr:TypedExpr, variable:TVar):Bool {
		var found = false;
		function visit(current:TypedExpr):Void {
			if (found) {
				return;
			}
			switch (current.expr) {
				case TBinop(OpAssign | OpAssignOp(_), target, _) if (isLocal(target, variable)):
					found = true;
				case _:
					TypedExprTools.iter(current, visit);
			}
		}
		visit(expr);
		return found;
	}

	/** True when `expr` holds a `break` or `continue` at any depth. **/
	static function hasLoopControl(expr:TypedExpr):Bool {
		var found = false;
		function visit(current:TypedExpr):Void {
			if (found) {
				return;
			}
			switch (current.expr) {
				case TBreak | TContinue:
					found = true;
				case _:
					TypedExprTools.iter(current, visit);
			}
		}
		visit(expr);
		return found;
	}
}
#end
