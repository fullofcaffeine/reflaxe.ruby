package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.EnumField;
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.naming.RubyNaming;

/**
	Names the locals that hold enum constructor arguments in a lowered `switch`.

	Haxe's pattern matcher reads each constructor argument into a temporary and
	then copies the temporary into the pattern variable:

	```haxe
	switch (shape) { case Rect(width, _): width; ... }
	// typed AST: var _g = shape.width; var _g1 = shape.height; var width = _g; width
	```

	Lowered one statement at a time, that gives Ruby a pair of locals for every
	argument (`g = shape.width` then `width = g`) and a read of every argument the
	pattern ignores. This service removes both when that keeps every value the
	same, so the arm reads `width = shape.width`.

	The change is only in naming. The typed AST is not rewritten: the temporary
	keeps its place, and its Ruby local takes the name of the pattern variable.
	The pattern variable then shares that Ruby local, so its own declaration
	becomes `width = width`, which `assign` leaves out. Two locals can share one
	Ruby local when both hold the same value wherever either is read:

	- The temporary is never assigned after its declaration (the matcher never
	  does), and the pattern variable is never assigned either. A pattern
	  variable that the arm reassigns can share only when the temporary has no
	  other reader, so nothing reads the temporary after the change.
	- The pattern variable is declared in straight-line code of the temporary's
	  block, not inside a nested function or a loop, where one Haxe declaration
	  makes a new variable on every call or pass.

	A Haxe local is visible only after its declaration in its own block, so the
	statements after the temporary in the same block hold every reader. The
	shared local is assigned at the temporary's place, before every one of them.

	When the matcher matches the temporary further (a nested constructor, array,
	or structure pattern), the name of a pattern variable can describe a
	different argument on another path, as in `Node(Empty, x) | Node(x, Empty)`.
	There the temporary takes a pattern variable's name only when it is the
	constructor parameter's own name. Otherwise the matcher's name stays.

	An extraction that nothing reads is left out. It reads a field of an enum
	value that the switch has already matched, which has no effect.

	The service is pure and has no dependency on `RubyCompiler`: the caller
	passes the current method's Ruby local names.
**/
class RubyEnumParameterBindings {
	/**
		Prepares `statements[index]` when it reads an enum argument into a
		temporary: gives the temporary and the pattern variables it is copied into
		one Ruby local in `names`. Returns true when nothing reads the temporary,
		so the caller leaves the statement out.
	**/
	public static function declare(statements:Array<TypedExpr>, index:Int, localName:TVar->String, names:Map<Int, String>):Bool {
		var temp:TVar = null;
		var extraction:TypedExpr = null;
		switch (statements[index].expr) {
			case TVar(variable, init = {expr: TEnumParameter(_, _, _)}):
				temp = variable;
				extraction = init;
			case _:
				return false;
		}
		if (names.exists(temp.id)) {
			return false;
		}
		var readers = new TempReaders(temp);
		for (later in index + 1...statements.length) {
			readers.scan(statements[later], true);
		}
		if (readers.count == 0) {
			return readsLocalSubject(extraction);
		}
		if (readers.assigned.exists(temp.id)) {
			return false;
		}
		var parameter = parameterName(extraction);
		var shared:Null<String> = null;
		var sharedName:Null<String> = null;
		for (alias in readers.aliases) {
			var sole = readers.count == 1;
			if (!sole && readers.assigned.exists(alias.id)) {
				continue;
			}
			if (shared == null) {
				if (readers.matchedFurther && alias.name != parameter) {
					continue;
				}
				shared = names.exists(alias.id) ? names.get(alias.id) : localName(alias);
				sharedName = alias.name;
				names.set(temp.id, shared);
			} else if (alias.name == sharedName && !names.exists(alias.id)) {
				names.set(alias.id, shared);
			}
		}
		return false;
	}

	/**
		The statement for a local declaration. A pattern variable that shares the
		temporary's Ruby local (see `declare`) gives `local = local`, which is left
		out.
	**/
	public static function assign(target:RubyExpr, value:RubyExpr):RubyStatement {
		return switch [target, value] {
			case [RubyLocal(name), RubyLocal(source)] if (name == source): RubyNoop;
			case _: RubyAssign(target, value);
		}
	}

	/** The Ruby field that holds argument `index` of an enum constructor, or null. **/
	public static function fieldName(field:EnumField, index:Int):Null<String> {
		return switch (TypeTools.follow(field.type)) {
			case TFun(args, _) if (index >= 0 && index < args.length):
				RubyNaming.toLocalName(args[index].name);
			case _:
				null;
		}
	}

	/** The Haxe name of the constructor parameter that `extraction` reads. **/
	static function parameterName(extraction:TypedExpr):Null<String> {
		return switch (extraction.expr) {
			case TEnumParameter(_, field, index):
				switch (TypeTools.follow(field.type)) {
					case TFun(args, _) if (index >= 0 && index < args.length): args[index].name;
					case _: null;
				}
			case _: null;
		}
	}

	/** Whether the extraction reads a field of a local, which has no effect to keep. **/
	static function readsLocalSubject(extraction:TypedExpr):Bool {
		return switch (extraction.expr) {
			case TEnumParameter({expr: TLocal(_)}, _, _): true;
			case _: false;
		}
	}
}

/** The readers of one temporary in the statements after its declaration. **/
private class TempReaders {
	final temp:TVar;

	/** Every expression that reads the temporary, declarations included. **/
	public var count = 0;

	/** Locals declared as a copy of the temporary in straight-line code, in source order. **/
	public final aliases:Array<TVar> = [];

	/** Ids of locals that are assigned or stepped (`=`, `+=`, `++`). **/
	public final assigned = new Map<Int, Bool>();

	/** Whether a nested pattern reads a part of the temporary. **/
	public var matchedFurther = false;

	public function new(temp:TVar) {
		this.temp = temp;
	}

	/** `straight` is false inside a nested function or a loop. **/
	public function scan(expr:TypedExpr, straight:Bool):Void {
		switch (expr.expr) {
			case TLocal(variable) if (variable.id == temp.id):
				count++;
			case TVar(variable, {expr: TLocal(source)}) if (source.id == temp.id):
				count++;
				if (straight) {
					aliases.push(variable);
				}
			case TBinop(OpAssign | OpAssignOp(_), target = {expr: TLocal(variable)}, value):
				assigned.set(variable.id, true);
				scan(target, straight);
				scan(value, straight);
			case TUnop(OpIncrement | OpDecrement, _, target = {expr: TLocal(variable)}):
				assigned.set(variable.id, true);
				scan(target, straight);
			case TEnumIndex(subject = {expr: TLocal(variable)}) | TEnumParameter(subject = {expr: TLocal(variable)}, _, _) | TField(subject = {
				expr: TLocal(variable)
			}, _) if (variable.id == temp.id):
				matchedFurther = true;
				scan(subject, straight);
			case TArray(subject = {expr: TLocal(variable)}, position) if (variable.id == temp.id):
				matchedFurther = true;
				scan(subject, straight);
				scan(position, straight);
			case TFunction(_) | TWhile(_, _, _) | TFor(_, _, _):
				TypedExprTools.iter(expr, child -> scan(child, false));
			case _:
				TypedExprTools.iter(expr, child -> scan(child, straight));
		}
	}
}
#end
