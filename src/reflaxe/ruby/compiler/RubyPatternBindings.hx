package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassField;
import haxe.macro.Type.EnumField;
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.naming.RubyNaming;

/**
	Names the locals that hold the parts a lowered `switch` matches: enum
	constructor arguments, array elements, and structure fields.

	Haxe's pattern matcher reads each part into a temporary and then copies the
	temporary into the pattern variable:

	```haxe
	switch (shape) { case Rect(width, _): width; ... }
	// typed AST: var _g = shape.width; var _g1 = shape.height; var width = _g; width
	switch (pair) { case [a, b]: a + b; ... }
	// typed AST: var _g = pair[0]; var _g1 = pair[1]; var a = _g; var b = _g1; a + b
	switch (point) { case {x: a}: a; }
	// typed AST: var _g = point.x; var _g1 = point.y; var a = _g; a
	```

	Lowered one statement at a time, that gives Ruby a pair of locals for every
	part (`g = shape.width` then `width = g`) and a read of every part the
	pattern ignores. This service removes both when that keeps every value the
	same, so the arm reads `width = shape.width`, `a = pair[0]`, or
	`a = point.x`.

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

	An enum argument can only come from the matcher. An array element or a
	structure field read can also be user code (`var first = list[0]`), so it
	counts only when the local has the matcher's name (`_g`, `_g1`, ...): a
	user's own local keeps its name.

	When the matcher matches the temporary further (a nested constructor, array,
	or structure pattern), the name of a pattern variable can describe a
	different part on another path, as in `Node(Empty, x) | Node(x, Empty)`.
	There the temporary takes a pattern variable's name only when it is the
	part's own name: the constructor parameter or the structure field. An array
	element has no name of its own, so the matcher's name stays.

	A read that nothing uses is left out when it has no effect:

	- an enum argument of a local: the switch has already matched the value;
	- an element of a local Array: the matcher has already read the array's
	  length, so the array is not null, and reading an element of a Ruby Array
	  has no effect;
	- a field of a local whose previous statement reads another field of the
	  same local: a null value has already failed there, or read as null, so
	  the second read adds nothing. The first field read stays.

	The service is pure and has no dependency on `RubyCompiler`: the caller
	passes the current method's Ruby local names.
**/
class RubyPatternBindings {
	/**
		Prepares `statements[index]` when it reads a matched part into a
		temporary: gives the temporary and the pattern variables it is copied
		into one Ruby local in `names`. Returns true when nothing reads the
		temporary and the read has no effect, so the caller leaves the statement
		out.
	**/
	public static function declare(statements:Array<TypedExpr>, index:Int, localName:TVar->String, names:Map<Int, String>):Bool {
		var part = matchedPart(statements, index);
		if (part == null || names.exists(part.temp.id)) {
			return false;
		}
		var temp = part.temp;
		var readers = new TempReaders(temp);
		for (later in index + 1...statements.length) {
			readers.scan(statements[later], true);
		}
		if (readers.count == 0) {
			return part.unreadIsInert;
		}
		if (readers.assigned.exists(temp.id)) {
			return false;
		}
		var shared:Null<String> = null;
		var sharedName:Null<String> = null;
		for (alias in readers.aliases) {
			var sole = readers.count == 1;
			if (!sole && readers.assigned.exists(alias.id)) {
				continue;
			}
			if (shared == null) {
				if (readers.matchedFurther && alias.name != part.name) {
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
		var name = parameterName(field, index);
		return name == null ? null : RubyNaming.toLocalName(name);
	}

	/** The matched part that `statements[index]` reads into a temporary, or null. **/
	static function matchedPart(statements:Array<TypedExpr>, index:Int):Null<MatchedPart> {
		return switch (statements[index].expr) {
			case TVar(temp, {expr: TEnumParameter(subject, field, argument)}):
				{temp: temp, name: parameterName(field, argument), unreadIsInert: isLocal(subject)};
			case TVar(temp, {expr: TArray(subject = {expr: TLocal(_)}, {expr: TConst(TInt(_))})}) if (isMatcherTemp(temp)):
				{temp: temp, name: null, unreadIsInert: isArray(subject)};
			case TVar(temp, {expr: TField({expr: TLocal(owner)}, FAnon(_.get() => field) | FInstance(_, _, _.get() => field))}) if (isMatcherTemp(temp)):
				{
					temp: temp,
					name: field.name,
					unreadIsInert: isPlainRead(field) && index > 0 && readsFieldOf(statements[index - 1], owner)
				};
			case _:
				null;
		}
	}

	/** The Haxe name of parameter `index` of an enum constructor, or null. **/
	static function parameterName(field:EnumField, index:Int):Null<String> {
		return switch (TypeTools.follow(field.type)) {
			case TFun(args, _) if (index >= 0 && index < args.length): args[index].name;
			case _: null;
		}
	}

	/** Whether `variable` has a name of the matcher's temporaries (`_g`, `_g1`, ...). **/
	static function isMatcherTemp(variable:TVar):Bool {
		return ~/^_g[0-9]*$/.match(variable.name);
	}

	static function isLocal(expr:TypedExpr):Bool {
		return expr.expr.match(TLocal(_));
	}

	static function isArray(expr:TypedExpr):Bool {
		return switch (TypeTools.follow(expr.t)) {
			case TInst(_.get() => {pack: [], name: "Array"}, _): true;
			case _: false;
		}
	}

	/** Whether reading `field` reads a stored value, with no getter to call. **/
	static function isPlainRead(field:ClassField):Bool {
		return field.kind.match(FVar(AccNormal | AccNo, _));
	}

	/** Whether `statement` reads a field of `owner` into a matcher temporary. **/
	static function readsFieldOf(statement:TypedExpr, owner:TVar):Bool {
		return switch (statement.expr) {
			case TVar(temp, {expr: TField({expr: TLocal(read)}, FAnon(_) | FInstance(_, _, _))}): read.id == owner.id && isMatcherTemp(temp);
			case _: false;
		}
	}
}

/** A temporary that holds one matched part. **/
private typedef MatchedPart = {
	var temp:TVar;

	/** The part's own Haxe name: the constructor parameter or structure field; null for an array element. **/
	var name:Null<String>;

	/** Whether the read can be left out when nothing reads the temporary. **/
	var unreadIsInert:Bool;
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
