package reflaxe.ruby.ast;

import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyFile;
import reflaxe.ruby.ast.RubyAST.RubyMethodParameter;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyASTChildren.RubyStatementChildRole;

/**
	Validates structural Ruby invariants before punctuation is emitted.

	The typed AST already prevents most malformed combinations. This pass owns
	cross-node rules such as keeping declarations out of executable expression
	bodies and ensuring each runtime helper use still agrees with its selected
	semantic intent.

	The pass is read-only: it walks the tree with `RubyASTChildren.walk*`,
	which visits children without rebuilding nodes. It runs once for each
	printed file. A subtree that the compiler prints into raw Ruby text (a
	print-reembed site, `RubyASTPrinter.printEmbedded*`) is opaque to that file
	pass, so the printer queues it with `defer*`, and the next file validation
	checks every queued subtree once, with the same rules and messages.
	`validatePending` checks what is still queued when the last file has
	been printed. Each node is therefore validated exactly once, and no file
	text is returned before everything in it has been validated.
**/
class RubyASTValidator {
	/** Subtrees printed into raw Ruby text since the last validation: expressions, then statement lists. **/
	static var pendingExprs:Array<RubyExpr> = [];

	static var pendingStatements:Array<Array<RubyStatement>> = [];

	/** Validates one file and every subtree queued since the last validation. **/
	public static function validateFile(file:RubyFile):Void {
		if (file == null || file.statements == null) {
			fail("a Ruby file must have a statement list");
		}
		RubyASTChildren.walkFileImmediate(file, validateStatement);
		validatePending();
	}

	/** Validates a standalone expression at once (tests and standalone printing). **/
	public static function validateExpr(expr:RubyExpr):Void {
		if (expr == null) {
			fail("an expression cannot be null");
		}
		switch (expr) {
			case RubyNil | RubyBool(_) | RubyInt(_) | RubyFloat(_) | RubyString(_) | RubySymbol(_) | RubyBreak | RubyNext | RubyRawExpr(_):
			case RubyRegexp(source):
				// `#` starts interpolation only before `{`, `$`, or `@`.
				if (source == "" || ~/[\r\n]|(^|[^\\])(\\\\)*\/|#[{$@]/.match(source)) {
					fail("a Ruby regexp literal needs one-line source with every / escaped and no interpolation");
				}
			case RubyLocal(name):
				// Legacy producers still use this leaf for a few target identifiers.
				// New constant-path producers must use RubyConstantPath so their syntax
				// receives the stronger validation below.
				requireName(name, "local or legacy identifier");
			case RubyInstanceVariable(name):
				requireIdentifier(name, "instance variable");
			case RubyConstantPath(path):
				requireConstantPath(path, "expression");
			case RubyArray(values):
				requireList(values, "a Ruby array");
			case RubyHash(fields) | RubySymbolHash(fields):
				requireList(fields, "a Ruby hash");
				for (field in fields) {
					if (field == null) {
						fail("a Ruby hash field cannot be null");
					}
				}
			case RubyIndex(_, _):
			case RubyMember(_, name) | RubySafeMember(_, name):
				requireMemberName(name, "Ruby member");
			case RubyBinary(_, _, _) | RubyUnary(_, _) | RubyConditional(_, _, _) | RubyBegin(_) | RubyRaise(_):
			case RubyBeginRescue(body, rescues):
				requireList(body, "a Ruby begin/rescue expression");
				requireList(rescues, "a Ruby begin/rescue expression");
				if (rescues.length == 0) {
					fail("a Ruby begin/rescue expression must have at least one rescue arm");
				}
				for (rescue in rescues) {
					if (rescue == null) {
						fail("a Ruby rescue arm cannot be null");
					}
					requireList(rescue.body, "a Ruby rescue arm");
					requireList(rescue.exceptionClasses, "a Ruby rescue arm");
					if (rescue.exceptionClasses.length == 0) {
						fail("a Ruby rescue arm must name at least one exception class");
					}
					for (exceptionClass in rescue.exceptionClasses) {
						requireConstantPath(exceptionClass, "rescue exception");
					}
					if (rescue.binding != null) {
						requireLocalName(rescue.binding, "rescue binding");
					}
				}
			case RubyLambda(args, _):
				validateNames(args, "lambda parameter");
			case RubyCallableLambda(args, _):
				validateMethodParameterShapes(args);
			case RubyCall(_, name, _):
				requireName(name, "call");
			case RubyCallableCall(_, name, args, block):
				requireName(name, "call");
				validateCallArgumentShapes(args);
				if (block != null) {
					validateNames(block.args, "block parameter");
				}
			case RubyYield(_):
			case RubyCase(_, branches, _):
				if (branches == null) {
					fail("a Ruby case must have a branch list");
				}
				for (branch in branches) {
					if (branch == null) {
						fail("a Ruby case branch cannot be null");
					}
					if (branch.values == null || branch.values.length == 0) {
						fail("a Ruby case branch must have at least one when value");
					}
				}
			case RubyRuntimeCall(use, _):
				RubyRuntimePlan.validate(use);
		}
		RubyASTChildren.walkExprImmediate(expr, validateExpr, validateStatement);
	}

	/** Queues an expression that the printer embeds in raw Ruby text; the next validation checks it. **/
	public static function deferExpr(expr:RubyExpr):Void {
		pendingExprs.push(expr);
	}

	/** Queues a statement list that the printer embeds in raw Ruby text, as top-level statements of a file. **/
	public static function deferStatements(statements:Array<RubyStatement>):Void {
		pendingStatements.push(statements);
	}

	/**
		Validates every queued subtree once, and empties the queue first so a
		failure is reported once.
	**/
	public static function validatePending():Void {
		if (pendingExprs.length == 0 && pendingStatements.length == 0) {
			return;
		}
		var exprs = pendingExprs;
		var statementLists = pendingStatements;
		pendingExprs = [];
		pendingStatements = [];
		for (expr in exprs) {
			validateExpr(expr);
		}
		for (statements in statementLists) {
			validateFile({modulePath: [], statements: statements});
		}
	}

	static function validateStatement(statement:RubyStatement, context:RubyStatementChildRole):Void {
		if (statement == null) {
			fail("a statement cannot be null");
		}
		switch (statement) {
			case RubyNoop | RubyComment(_) | RubyRawStatement(_):
			case RubyStatementSequence(body):
				requireList(body, "a Ruby statement sequence");
			case RubyLocated(position, _):
				if (position == null || position.line < 1) {
					fail("a located statement needs a file and a line");
				}
			case RubyModuleDecl(name, _) | RubyClassDecl(name, _):
				requireDeclarationContext(context);
				requireName(name, "declaration");
			case RubyClassDeclWithSuper(name, superclass, _):
				requireDeclarationContext(context);
				requireName(name, "declaration");
				requireName(superclass, "superclass");
			case RubySingletonClassDecl(_):
				requireDeclarationContext(context);
			case RubyDeclarationBlock(method, _):
				requireDeclarationContext(context);
				// The printer writes `method do`; a receiver or arguments would need another node.
				requireIdentifier(method, "declaration block method");
			case RubyMethodDecl(name, args, _):
				requireDeclarationContext(context);
				requireName(name, "method");
				validateMethodParameterShapes(args);
			case RubySingletonMethodDecl(name, args, _):
				requireDeclarationContext(context);
				requireName(name, "singleton method");
				// The printer writes the `self.` receiver; a dotted name would print it twice.
				if (name.indexOf(".") != -1) {
					fail("a singleton method name cannot contain a receiver: " + name);
				}
				validateMethodParameterShapes(args);
			case RubyAttributeDecl(_, name, _):
				requireDeclarationContext(context);
				// Ruby accepts only an identifier as an attribute name.
				requireIdentifier(name, "attribute");
			case RubyVisibilityDecl(_, name):
				requireDeclarationContext(context);
				requireMemberName(name, "visibility target");
			case RubyModuleMixinDecl(_, module):
				requireDeclarationContext(context);
				requireName(module, "mixin module");
			case RubyDefineSingletonMethod(name, args, _):
				// A runtime definition, not a declaration: valid in any body. The printer writes the name as a symbol.
				requireMemberName(name, "dynamically defined method");
				validateMethodParameterShapes(args);
			case RubyRequireDecl(_, path):
				// Ruby allows `require` in any body; the path is quoted by the printer.
				requireName(path, "require path");
			case RubyAssignIfNil(name, _):
				requireLocalName(name, "default assignment");
			case RubyExprStatement(_) | RubyAssign(_, _) | RubyReturn(_) | RubyReturnIf(_, _) | RubyIfStmt(_, _, _) | RubyWhileStmt(_, _) |
				RubyDoWhileStmt(_, _) | RubyBreakUnless(_):
		}
		RubyASTChildren.walkStatementImmediate(statement, validateExpr, validateStatement);
	}

	static function validateMethodParameterShapes(parameters:Array<RubyMethodParameter>):Void {
		if (parameters == null) {
			return;
		}
		for (parameter in parameters) {
			if (parameter == null) {
				fail("a Ruby method parameter cannot be null");
			}
			switch (parameter) {
				case RubyRequiredParameter(name) | RubyRestParameter(name) | RubyRequiredKeywordParameter(name) | RubyKeywordRestParameter(name) |
					RubyBlockParameter(name):
					requireName(name, "method parameter");
				case RubyOptionalParameter(name, _) | RubyOptionalKeywordParameter(name, _):
					requireName(name, "method parameter");
			}
		}
	}

	static function validateCallArgumentShapes(arguments:Array<RubyCallArgument>):Void {
		if (arguments == null) {
			return;
		}
		for (argument in arguments) {
			if (argument == null) {
				fail("a Ruby call argument cannot be null");
			}
			switch (argument) {
				case RubyPositionalArgument(_) | RubySplatArgument(_) | RubyKeywordSplatArgument(_) | RubyBlockPassArgument(_):
				case RubyKeywordArgument(name, _):
					requireName(name, "keyword argument");
			}
		}
	}

	static function validateNames(names:Array<String>, kind:String):Void {
		if (names == null) {
			return;
		}
		for (name in names) {
			requireName(name, kind);
		}
	}

	static function requireDeclarationContext(context:RubyStatementChildRole):Void {
		if (context != DeclarationBody) {
			fail("a declaration reached an executable statement or expression body");
		}
	}

	static function requireList<T>(values:Array<T>, kind:String):Void {
		if (values == null) {
			fail(kind + " must have a child list");
		}
	}

	static function requireName(name:String, kind:String):Void {
		if (name == null || StringTools.trim(name) == "") {
			fail(kind + " name cannot be empty");
		}
	}

	static function requireMemberName(name:String, kind:String):Void {
		if (name == null || !~/^[A-Za-z_][A-Za-z0-9_]*[!?=]?$/.match(name)) {
			fail("invalid " + kind + " name " + Std.string(name));
		}
	}

	static function requireIdentifier(name:String, kind:String):Void {
		if (name == null || !~/^[A-Za-z_][A-Za-z0-9_]*$/.match(name)) {
			fail("invalid " + kind + " name " + Std.string(name));
		}
	}

	static function requireConstantPath(name:String, kind:String):Void {
		if (name == null || !~/^(?:::)?[A-Z][A-Za-z0-9_]*(?:::[A-Z][A-Za-z0-9_]*)*$/.match(name)) {
			fail("invalid " + kind + " constant " + Std.string(name));
		}
	}

	static function requireLocalName(name:String, kind:String):Void {
		if (name == null || !~/^[a-z_][A-Za-z0-9_]*$/.match(name)) {
			fail("invalid " + kind + " local " + Std.string(name));
		}
	}

	static function fail(message:String):Void {
		throw new haxe.Exception("Internal Ruby AST validation error: " + message + ".");
	}
}
