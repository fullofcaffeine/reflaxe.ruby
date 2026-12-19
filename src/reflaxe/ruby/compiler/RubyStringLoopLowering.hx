package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassType;
import haxe.macro.Type.Ref;
import haxe.macro.Type.TVar;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.compiler.RubyLocalNames.LocalNameScope;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fullTypeName;

/**
	The `RubyCompiler` entry points this service needs. They are passed in, so the
	dependency stays one-way.

	- `localName` names a Haxe local in the method being lowered.
	- `names` is the local name scope of that method; the block parameters
	  are named in it by the rules of `RubyLocalNames.blockParameter`.
	- `statements` lowers a statement list.
**/
typedef RubyStringLoopLowerer = {
	var localName:TVar->String;
	var names:Void->LocalNameScope;
	var statements:Array<TypedExpr>->Array<RubyStatement>;
}

/** One recognised `for (i in 0...text.length)` loop. **/
private typedef CharacterLoop = {
	/** The String local that the loop reads. **/
	var text:TVar;

	/** The loop variable `i`. **/
	var index:TVar;

	/** The body after `var i = _g++`. **/
	var rest:Array<TypedExpr>;

	/** True when the body reads `i` other than in a character read. **/
	var readsIndex:Bool;

	/** The local of a first statement `var c = text.charAt(i)`, which then names the block parameter. **/
	var character:Null<TVar>;
}

/** A character read: `charAt`, `substr(i, 1)`, `charCodeAt`, or `StringTools.fastCodeAt`. **/
private typedef CharacterRead = {
	var text:TVar;
	var index:TVar;

	/** True for a character code, false for a one-character String. **/
	var code:Bool;
}

/**
	Owns the Ruby block form of a Haxe loop that reads a String one character at
	a time.

	String positions count code points (`docs/string-index-units.md`). Ruby
	finds character `i` of a UTF-8 String that is not ASCII by counting from
	its start, so a counter loop of `text.charAt(i)` calls takes time in
	proportion to the square of the length. Haxe rewrites
	`for (i in 0...text.length)` before the compiler sees it:

	```haxe
	{
		var _g = 0;
		var _g1 = text.length;
		while (_g < _g1) {
			var i = _g++;
			// body
		}
	}
	```

	When `text` is a local and the body reads `text.charAt(i)`,
	`text.substr(i, 1)`, `text.charCodeAt(i)`, or
	`StringTools.fastCodeAt(text, i)`, `statement` emits
	`text.each_char do |char| ... end`. Each read becomes the block parameter
	`char`, or `char.ord` for a code. `each_char` visits each character once,
	so the loop takes linear time. A body that also reads `i` gets
	`text.each_char.with_index do |char, i|`. A body that starts with
	`var c = text.charAt(i)`, and never assigns `c`, names the parameter `c`.

	The block form is used only when it gives the same results as the `while`:

	- `_g1` reads the length once, before the first pass, and `each_char`
	  visits that many characters. The body must not assign `text`, and a
	  closure must not capture it (it could assign it), so every read in the
	  body reads the same String. Haxe Strings are immutable, so the text cannot
	  change in place.
	- In pass `i`, `0 <= i < text.length`, so every read is in range: the
	  helper of the `while` form gives `text[i]` (or its `ord`), which is the
	  character that `each_char` yields. The body must not assign `i`.
	- `each_char` yields a broken character of a String that is not valid
	  UTF-8 as `text[i]` does, and `ord` raises for it in the same pass and at
	  the same read as `charCodeAt`. A binary String yields one byte for each
	  position in both forms.
	- The body must not name the counter or the length copy. Haxe makes both,
	  so a body cannot name them; the check keeps a hand-written loop of the
	  same shape correct.
	- `break`, `next`, `return`, the scope of a block parameter or a local,
	  and the names of the block parameters follow the Array rules of
	  `RubyArrayLoopLowering`.
	- A `null` text raises `NoMethodError` in both forms; only the method
	  named in the message changes (`each_char` in place of `length`).

	A loop without a character read keeps the `while` form, and so does every
	other read: a position other than `i` (such as `i + 1`) still calls the
	runtime helper. Only reads lowered while the loop body is lowered take the
	block parameter; `active` holds them, keyed by the id of `i`.
**/
class RubyStringLoopLowering {
	/** The block parameter of each loop whose body is being lowered, by the id of its loop variable. **/
	static var active:Map<Int, {text:Int, name:String}> = [];

	/** Clears request-local state; variable ids are only unique in one compilation. **/
	public static function reset():Void {
		active = [];
	}

	/** Bundles the compiler entry points; see `RubyStringLoopLowerer`. **/
	public static function lowerer(localName:TVar->String, names:Void->LocalNameScope,
			statements:Array<TypedExpr>->Array<RubyStatement>):RubyStringLoopLowerer {
		return {localName: localName, names: names, statements: statements};
	}

	/**
		Lowers `statements[index]` when the list is a character loop, or returns
		`null` so the caller lowers the statement in the ordinary way. The first
		statement gets the Ruby block and the other two get `RubyNoop`.
	**/
	public static function statement(statements:Array<TypedExpr>, index:Int, lowerer:RubyStringLoopLowerer):Null<RubyStatement> {
		var loop = recognise(statements);
		if (loop == null) {
			return null;
		}
		if (index > 0) {
			return RubyNoop;
		}
		var text = RubyLocal(lowerer.localName(loop.text));
		var body = loop.rest;
		var names = lowerer.names();
		function each(name:String, args:Array<String>):RubyStatement {
			active.set(loop.index.id, {text: loop.text.id, name: name});
			var lowered = lowerer.statements(body);
			active.remove(loop.index.id);
			var receiver = loop.readsIndex ? RubyMember(text, "each_char") : text;
			return RubyExprStatement(RubyCallableCall(receiver, loop.readsIndex ? "with_index" : "each_char", [], {args: args, body: lowered}));
		}
		function withCharacter(name:String):RubyStatement {
			return loop.readsIndex ? RubyLocalNames.blockParameter(names, loop.index, position -> each(name, [name, position])) : each(name, [name]);
		}
		if (loop.character == null) {
			return RubyLocalNames.syntheticBlockParameter(names, "char", withCharacter);
		}
		// The declaration is not lowered, so record the facts that statement lowering records for it.
		RubyStringConcatSemantics.declare(body, 0);
		RubyDynamicValueSemantics.declare(body[0]);
		body = body.slice(1);
		return RubyLocalNames.blockParameter(names, loop.character, withCharacter);
	}

	/**
		The block parameter for a character read in the body of a loop that
		`statement` is lowering, or `null`. `method` is the Haxe name of the
		read; for `fastCodeAt`, `receiver` is the text argument and `args` the
		arguments after it.
	**/
	public static function read(method:String, receiver:TypedExpr, args:Array<TypedExpr>):Null<RubyExpr> {
		var read = characterRead(method, receiver, args);
		var entry = read == null ? null : active.get(read.index.id);
		if (entry == null || entry.text != read.text.id) {
			return null;
		}
		return read.code ? RubyMember(RubyLocal(entry.name), "ord") : RubyLocal(entry.name);
	}

	static function recognise(statements:Array<TypedExpr>):Null<CharacterLoop> {
		if (statements.length != 3) {
			return null;
		}
		var counter = switch (statements[0].expr) {
			case TVar(variable, {expr: TConst(TInt(0))}): variable;
			case _: return null;
		}
		// `var _g1 = text.length;`
		var end:TVar;
		var text:TVar;
		switch (statements[1].expr) {
			case TVar(variable, {expr: TField({expr: TLocal(read)}, FInstance(owner, _, field))})
				if (isCoreClass(owner, "String") && field.toString() == "length"):
				end = variable;
				text = read;
			case _:
				return null;
		}
		// `while (_g < _g1) { var i = _g++; ... }`; a `switch` that uses `break` or `continue` adds `@:loopLabel`.
		var body = switch (unwrap(statements[2]).expr) {
			case TWhile(condition, {expr: TBlock(inner)}, true) if (inner.length >= 2 && isBound(condition, counter, end)): inner;
			case _: return null;
		}
		var index = switch (body[0].expr) {
			case TVar(variable, {expr: TUnop(OpIncrement, true, stepped)}) if (isLocal(stepped, counter)): variable;
			case _: return null;
		}
		if (text.capture) {
			return null;
		}
		var rest = body.slice(1);
		for (statement in rest) {
			if (mentions(statement, counter.id) || mentions(statement, end.id) || assigns(statement, text) || assigns(statement, index)) {
				return null;
			}
		}
		var reads = 0;
		var readsIndex = false;
		function visit(current:TypedExpr):Void {
			var read = callRead(current);
			if (read != null && read.text.id == text.id && read.index.id == index.id) {
				reads++;
				return;
			}
			switch (current.expr) {
				case TLocal(variable) if (variable.id == index.id):
					readsIndex = true;
				case _:
					TypedExprTools.iter(current, visit);
			}
		}
		for (statement in rest) {
			visit(statement);
		}
		if (reads == 0) {
			return null;
		}
		return {
			text: text,
			index: index,
			rest: rest,
			readsIndex: readsIndex,
			character: characterLocal(rest, text, index)
		};
	}

	/** The local of `var c = text.charAt(i)` (or `substr(i, 1)`) at the start of `rest`, when nothing assigns `c`. **/
	static function characterLocal(rest:Array<TypedExpr>, text:TVar, index:TVar):Null<TVar> {
		var variable:TVar;
		var read:Null<CharacterRead>;
		switch (rest[0].expr) {
			case TVar(declared, init) if (init != null):
				variable = declared;
				read = callRead(init);
			case _:
				return null;
		}
		if (read == null || read.code || read.text.id != text.id || read.index.id != index.id) {
			return null;
		}
		for (statement in rest) {
			if (assigns(statement, variable)) {
				return null;
			}
		}
		return variable;
	}

	/** The character read that the call `expr` makes, or `null`. **/
	static function callRead(expr:TypedExpr):Null<CharacterRead> {
		return switch (unwrap(expr).expr) {
			case TCall({expr: TField(target, FInstance(owner, _, field))}, args) if (isCoreClass(owner, "String")):
				characterRead(field.toString(), target, args);
			case TCall({expr: TField(_, FStatic(owner, field))}, args)
				if (args.length == 2 && isCoreClass(owner, "StringTools") && field.toString() == "fastCodeAt"):
				characterRead("fastCodeAt", args[0], args.slice(1));
			case _:
				null;
		}
	}

	/** A read of `text` at `index`, where both are locals, by the Haxe name of the method. **/
	static function characterRead(method:String, receiver:TypedExpr, args:Array<TypedExpr>):Null<CharacterRead> {
		var code = switch [method, args.length] {
			case ["charAt", 1]: false;
			case ["substr", 2] if (unwrap(args[1]).expr.match(TConst(TInt(1)))): false;
			case ["charCodeAt", 1] | ["fastCodeAt", 1]: true;
			case _: return null;
		}
		return switch [unwrap(receiver).expr, unwrap(args[0]).expr] {
			case [TLocal(text), TLocal(index)]: {text: text, index: index, code: code};
			case _: null;
		}
	}

	/** True for `counter < end`. **/
	static function isBound(condition:TypedExpr, counter:TVar, end:TVar):Bool {
		return switch (unwrap(condition).expr) {
			case TBinop(OpLt, left, right): isLocal(left, counter) && isLocal(right, end);
			case _: false;
		}
	}

	static function isCoreClass(owner:Ref<ClassType>, name:String):Bool {
		var classType = owner.get();
		return fullTypeName(classType.pack, classType.name) == name;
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

	/** True when `expr` reads or writes the local, in a nested function too. **/
	static function mentions(expr:TypedExpr, variableId:Int):Bool {
		var found = false;
		function visit(current:TypedExpr):Void {
			switch (current.expr) {
				case TLocal(read) if (read.id == variableId):
					found = true;
				case _ if (!found):
					TypedExprTools.iter(current, visit);
				case _:
			}
		}
		visit(expr);
		return found;
	}

	/** True when `expr` gives the local a new value, with `=`, a compound assignment, `++`, or `--`. **/
	static function assigns(expr:TypedExpr, variable:TVar):Bool {
		var found = false;
		function visit(current:TypedExpr):Void {
			switch (current.expr) {
				case TBinop(OpAssign | OpAssignOp(_), target, _) | TUnop(OpIncrement | OpDecrement, _, target) if (isLocal(target, variable)):
					found = true;
				case _ if (!found):
					TypedExprTools.iter(current, visit);
				case _:
			}
		}
		visit(expr);
		return found;
	}
}
#end
