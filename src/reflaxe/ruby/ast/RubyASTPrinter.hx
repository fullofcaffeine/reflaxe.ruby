package reflaxe.ruby.ast;

import reflaxe.ruby.ast.RubyAST;
import reflaxe.ruby.ast.RubyPrecedence.RubyLevel;
import reflaxe.ruby.compiler.RubyStageTimes;

/**
	The only owner of Ruby punctuation, precedence, escaping, and indentation.

	`printFile` and `printExpr` validate their tree first. The compiler's
	print-reembed sites use `printEmbeddedExpr` and `printEmbeddedStatements`
	instead: their text goes into a raw node, so the subtree is queued and
	`RubyASTValidator` checks it once, with the next file it validates
	(`validateEmbedded` checks what remains after the last file).
**/
class RubyASTPrinter {
	static final RUBY_BINARY_OPERATOR_METHODS = [
		"<=>", "==", "===", "!=", "=~", "!~", "+", "-", "*", "/", "%", "**", "<<", ">>", "&", "|", "^", "<", "<=", ">", ">="
	];

	public static function printFile(file:RubyFile):String {
		var validation = RubyStageTimes.enter(RubyStageSection.AstValidation);
		RubyASTValidator.validateFile(file);
		RubyStageTimes.leave(validation);
		return renderFile(file.statements);
	}

	/**
		Prints statements that the caller embeds in raw Ruby text, as the lines
		of a file without its final empty line. A print-reembed site: the
		statements are validated with the next file, as top-level statements.
	**/
	public static function printEmbeddedStatements(statements:Array<RubyStatement>):Array<String> {
		RubyASTValidator.deferStatements(statements);
		var lines = renderFile(statements).split("\n");
		if (lines.length > 0 && lines[lines.length - 1] == "") {
			lines.pop();
		}
		return lines;
	}

	/** `printEmbeddedExpr` for text that the caller follows with `.name` or `[...]`. **/
	public static function printEmbeddedReceiver(expr:RubyExpr):String {
		RubyASTValidator.deferExpr(expr);
		return renderOperand(expr, Primary);
	}

	/** Prints an expression that the caller embeds in raw Ruby text. A print-reembed site: the expression is validated with the next file. **/
	public static function printEmbeddedExpr(expr:RubyExpr):String {
		RubyASTValidator.deferExpr(expr);
		return renderExpr(expr);
	}

	/**
		Joins block parameters and printed body lines (from `printEmbeddedStatements`)
		into the text of a block for raw call text: `{ |x| body }` or `do |x| ... end`.
		With `lambda` it is a stabby lambda: `-> { body }`, `->(x) { body }`, or
		`->(x) do ... end`. A lambda declares its parameters in parentheses, because
		`-> { |x| ... }` is not valid Ruby (haxe_ruby-jlqg.88).
	**/
	public static function printBlockText(args:Array<String>, lines:Array<String>, lambda:Bool):String {
		var names = args.join(", ");
		var opener = !lambda ? "" : names == "" ? "-> " : "->(" + names + ") ";
		var blockParams = lambda || names == "" ? "" : "|" + names + "|";
		if (isInlineBlockBody(lines)) {
			return opener + "{ " + (blockParams == "" ? "" : blockParams + " ") + lines[0] + " }";
		}
		var out = [opener + (blockParams == "" ? "do" : "do " + blockParams)];
		for (line in lines) {
			out.push(indentation(1) + line);
		}
		out.push("end");
		return out.join("\n");
	}

	/** True when printed body lines fit a one-line block `{ ... }`: one line that is not a `return`. **/
	public static function isInlineBlockBody(lines:Array<String>):Bool {
		return lines.length == 1 && lines[0].indexOf("\n") == -1 && !StringTools.startsWith(StringTools.trim(lines[0]), "return");
	}

	/** Validates the embedded subtrees that no file validation has checked yet; the compiler calls it after the last file is printed. **/
	public static function validateEmbedded():Void {
		var validation = RubyStageTimes.enter(RubyStageSection.AstValidation);
		RubyASTValidator.validatePending();
		RubyStageTimes.leave(validation);
	}

	static function renderFile(statements:Array<RubyStatement>):String {
		var lines = new Array<String>();
		for (statement in statements) {
			writeStatement(lines, statement, 0);
		}
		if (lines.length == 0 || lines[lines.length - 1] != "") {
			lines.push("");
		}
		var text = normalizeLineEndings(lines.join("\n"));
		RubyStageTimes.count(RubyStageCounter.PrintFileCalls);
		RubyStageTimes.count(RubyStageCounter.PrintedCharacters, text.length);
		return text;
	}

	static function writeStatement(lines:Array<String>, statement:RubyStatement, indentLevel:Int):Void {
		var indent = indentation(indentLevel);
		switch (statement) {
			case RubyNoop:
				return;
			case RubyComment(text):
				lines.push(indent + "# " + text);
			case RubyRawStatement(code):
				for (line in splitCodeLines(code)) {
					lines.push(indent + line);
				}
			case RubyStatementSequence(body):
				for (child in body) {
					writeStatement(lines, child, indentLevel);
				}
			case RubyModuleDecl(name, body):
				lines.push(indent + "module " + name);
				writeBody(lines, body, indentLevel + 1);
				lines.push(indent + "end");
			case RubyClassDecl(name, body):
				lines.push(indent + "class " + name);
				writeBody(lines, body, indentLevel + 1);
				lines.push(indent + "end");
			case RubyClassDeclWithSuper(name, superclass, body):
				lines.push(indent + "class " + name + " < " + superclass);
				writeBody(lines, body, indentLevel + 1);
				lines.push(indent + "end");
			case RubySingletonClassDecl(body):
				lines.push(indent + "class << self");
				writeBody(lines, body, indentLevel + 1);
				lines.push(indent + "end");
			case RubyMethodDecl(name, args, body):
				lines.push(indent + "def " + name + "(" + printMethodParameters(args) + ")");
				writeBody(lines, body, indentLevel + 1);
				lines.push(indent + "end");
			case RubySingletonMethodDecl(name, args, body):
				lines.push(indent + "def self." + name + "(" + printMethodParameters(args) + ")");
				writeBody(lines, body, indentLevel + 1);
				lines.push(indent + "end");
			case RubyDeclarationBlock(method, body):
				lines.push(indent + method + " do");
				writeBody(lines, body, indentLevel + 1);
				lines.push(indent + "end");
			case RubyDefineSingletonMethod(name, args, body):
				// A method body: `do ... end` even for one line, like the body of `def`.
				var parameters = printMethodParameters(args);
				lines.push(indent + "define_singleton_method(" + rubySymbol(name) + ") do" + (parameters == "" ? "" : " |" + parameters + "|"));
				writeBody(lines, body, indentLevel + 1);
				lines.push(indent + "end");
			case RubyAttributeDecl(kind, name, visibility):
				var macroName = switch (kind) {
					case RubyAttrAccessor: "attr_accessor";
					case RubyAttrReader: "attr_reader";
					case RubyAttrWriter: "attr_writer";
				}
				lines.push(indent + (visibility == RubyProtectedMember ? "protected " : "") + macroName + " :" + name);
			case RubyVisibilityDecl(visibility, name):
				lines.push(indent + (visibility == RubyProtectedMember ? "protected" : "public") + " :" + name);
			case RubyModuleMixinDecl(kind, module):
				var keyword = switch (kind) {
					case RubyIncludeModule: "include";
					case RubyPrependModule: "prepend";
					case RubyExtendModule: "extend";
				}
				lines.push(indent + keyword + " " + module);
			case RubyRequireDecl(kind, path):
				lines.push(indent + (kind == RubyRequireRelativePath ? "require_relative " : "require ") + quoteRubyString(path));
			case RubyExprStatement(expr):
				for (line in splitCodeLines(printStatementExpr(expr))) {
					lines.push(indent + line);
				}
			case RubyAssign(target, value):
				var valueLines = splitCodeLines(renderExpr(value));
				if (valueLines.length == 0) {
					lines.push(indent + renderExpr(target) + " = ");
				} else {
					lines.push(indent + renderExpr(target) + " = " + valueLines[0]);
					for (line in valueLines.slice(1)) {
						lines.push(indent + line);
					}
				}
			case RubyAssignIfNil(name, value):
				lines.push(indent + name + " = " + renderExpr(value) + " if " + name + ".nil?");
			case RubyReturn(value):
				if (value == null) {
					lines.push(indent + "return");
				} else {
					// Expressions such as a call with a `do ... end` block span lines.
					// Prefix every rendered line with the enclosing statement indent so
					// returned blocks remain nested like handwritten Ruby.
					var valueLines = splitCodeLines(renderExpr(value));
					lines.push(indent + "return " + valueLines[0]);
					for (line in valueLines.slice(1)) {
						lines.push(indent + line);
					}
				}
			case RubyReturnIf(value, cond):
				for (line in splitCodeLines("return " + renderExpr(value) + " if " + renderExpr(cond))) {
					lines.push(indent + line);
				}
			case RubyIfStmt(cond, thenBody, elseBody):
				lines.push(indent + "if " + renderExpr(cond));
				writeBody(lines, thenBody, indentLevel + 1);
				if (elseBody != null && elseBody.length > 0) {
					lines.push(indent + "else");
					writeBody(lines, elseBody, indentLevel + 1);
				}
				lines.push(indent + "end");
			case RubyWhileStmt(cond, body):
				lines.push(indent + "while " + renderExpr(cond));
				writeBody(lines, body, indentLevel + 1);
				lines.push(indent + "end");
			case RubyDoWhileStmt(cond, body):
				lines.push(indent + "begin");
				writeBody(lines, body, indentLevel + 1);
				var condLines = splitCodeLines(renderExpr(cond));
				lines.push(indent + "end while " + condLines[0]);
				for (line in condLines.slice(1)) {
					lines.push(indent + line);
				}
			case RubyBreakUnless(cond):
				var condLines = splitCodeLines(renderExpr(cond));
				lines.push(indent + "break unless " + condLines[0]);
				for (line in condLines.slice(1)) {
					lines.push(indent + line);
				}
		}
	}

	public static function printExpr(expr:RubyExpr):String {
		var validation = RubyStageTimes.enter(RubyStageSection.AstValidation);
		RubyASTValidator.validateExpr(expr);
		RubyStageTimes.leave(validation);
		return renderExpr(expr);
	}

	static function renderExpr(expr:RubyExpr):String {
		return switch (expr) {
			case RubyNil: "nil";
			case RubyBool(value): value ? "true" : "false";
			case RubyInt(value): value;
			case RubyFloat(value): normalizeFloatLiteral(value);
			case RubyString(value): quoteRubyString(value);
			case RubySymbol(value): rubySymbol(value);
			case RubyRegexp(source): "/" + source + "/";
			case RubyLocal(name): name;
			case RubyInstanceVariable(name): "@" + name;
			case RubyConstantPath(path): path;
			case RubyArray(values): "[" + [for (value in values) renderExpr(value)].join(", ") + "]";
			case RubyHash(fields): "{" + [
					for (field in fields)
						quoteRubyString(field.key) + " => " + renderExpr(field.value)
				].join(", ") + "}";
			case RubySymbolHash(fields): "{" + [
					for (field in fields)
						isSimpleRubyLabel(field.key) ? field.key + ": " + renderExpr(field.value) : rubySymbol(field.key) + " => " + renderExpr(field.value)
				].join(", ") + "}";
			case RubyIndex(receiver, index): renderOperand(receiver, Primary) + "[" + renderExpr(index) + "]";
			case RubyMember(receiver, name): renderOperand(receiver, Primary) + "." + name;
			case RubyBinary(op, left, right): renderBinary(op, left, right);
			case RubyUnary(op, value): "(" + RubyPrecedence.prefix(op, renderExpr(value), levelOf(value)) + ")";
			case RubyConditional(cond, thenExpr, elseExpr):
				"("
				+ renderOperand(cond, LogicalOr)
				+ " ? "
				+ renderOperand(thenExpr, LogicalOr)
				+ " : "
				+ renderOperand(elseExpr, LogicalOr)
				+ ")";
			case RubyBegin(body): printBegin(body);
			case RubyBeginRescue(body, rescues): printBeginRescue(body, rescues);
			case RubyLambda(args, body): printLambda(args, body);
			case RubyCallableLambda(args, body): printCallableLambda(args, body);
			case RubyCall(receiver, name, args):
				var printedArgs = args == null ? "" : [for (arg in args) renderExpr(arg)].join(", ");
				if (receiver != null && isRubyBinaryOperatorName(name) && args != null && args.length == 1) {
					renderBinary(name, receiver, args[0]);
				} else if (receiver != null && isRubyWriterName(name) && args != null && args.length == 1) {
					"(" + printWriterAssignment(receiver, name, args[0]) + ")";
				} else if (receiver != null && name == "[]=" && args != null && args.length == 2) {
					"(" + printIndexAssignment(receiver, args[0], args[1]) + ")";
				} else {receiver == null ? name + "(" + printedArgs + ")" : renderOperand(receiver, Primary)
					+ "."
					+ name
					+ "("
					+ printedArgs
					+ ")";
				}
			case RubyCallableCall(receiver, name, args, block):
				printCallableCall(receiver, name, args, block);
			case RubyYield(args): args == null || args.length == 0 ? "yield" : "yield(" + [for (arg in args) renderExpr(arg)].join(", ") + ")";
			case RubyCase(scrutinee, branches, defaultBody): printCase(scrutinee, branches, defaultBody);
			case RubyRuntimeCall(use, args):
				RubyRuntimePlan.rubyReceiver(use)
				+ "."
				+ use.helper.rubyName()
				+ "("
				+ (args == null ? "" : [for (arg in args) renderExpr(arg)].join(", "))
				+ ")";
			case RubyRaise(exception): "(" + printRaise(exception) + ")";
			case RubyBreak: "(break)";
			case RubyNext: "(next)";
			case RubyRawExpr(code): code;
		}
	}

	static function printMethodParameters(parameters:Null<Array<RubyMethodParameter>>):String {
		return parameters == null ? "" : [for (parameter in parameters) printMethodParameter(parameter)].join(", ");
	}

	static function printMethodParameter(parameter:RubyMethodParameter):String {
		return switch (parameter) {
			case RubyRequiredParameter(name): name;
			case RubyOptionalParameter(name, defaultValue): name + " = " + renderExpr(defaultValue);
			case RubyRestParameter(name): "*" + name;
			case RubyRequiredKeywordParameter(name): name + ":";
			case RubyOptionalKeywordParameter(name, defaultValue): name + ": " + renderExpr(defaultValue);
			case RubyKeywordRestParameter(name): "**" + name;
			case RubyBlockParameter(name): "&" + name;
		}
	}

	static function printStatementExpr(expr:RubyExpr):String {
		return switch (expr) {
			case RubyRaise(exception):
				printRaise(exception);
			case RubyBreak:
				"break";
			case RubyNext:
				"next";
			case RubyCall(receiver, name, args) if (receiver != null && isRubyWriterName(name) && args != null && args.length == 1):
				printWriterAssignment(receiver, name, args[0]);
			case RubyCall(receiver, "[]=", args) if (receiver != null && args != null && args.length == 2):
				printIndexAssignment(receiver, args[0], args[1]);
			case _: renderExpr(expr);
		}
	}

	static function printWriterAssignment(receiver:RubyExpr, name:String, value:RubyExpr):String {
		return renderOperand(receiver, Primary) + "." + name.substr(0, name.length - 1) + " = " + renderExpr(value);
	}

	/** `receiver.[]=(index, value)`, the call that Ruby's index assignment makes, in its assignment form. **/
	static function printIndexAssignment(receiver:RubyExpr, index:RubyExpr, value:RubyExpr):String {
		return renderOperand(receiver, Primary) + "[" + renderExpr(index) + "] = " + renderExpr(value);
	}

	static function printCallArgument(argument:RubyCallArgument):String {
		return switch (argument) {
			case RubyPositionalArgument(value): renderExpr(value);
			case RubySplatArgument(value): "*" + renderExpr(value);
			case RubyKeywordArgument(name, value): name + ": " + renderExpr(value);
			case RubyKeywordSplatArgument(value): "**" + renderExpr(value);
			case RubyBlockPassArgument(value): "&" + renderExpr(value);
		}
	}

	static function printCallableCall(receiver:Null<RubyExpr>, name:String, args:Array<RubyCallArgument>, block:Null<RubyBlock>):String {
		if (receiver != null && block == null && isRubyBinaryOperatorName(name) && args != null && args.length == 1) {
			switch (args[0]) {
				case RubyPositionalArgument(value):
					return renderBinary(name, receiver, value);
				case _:
			}
		}
		var printedArgs = args == null ? "" : [for (arg in args) printCallArgument(arg)].join(", ");
		var callable = receiver == null ? name : renderOperand(receiver, Primary) + "." + name;
		// Rubyists conventionally omit empty parentheses when a native block is
		// attached (`items.each { ... }`). Keep parentheses for ordinary calls and
		// calls with arguments, where they make precedence explicit.
		var call = block != null && printedArgs == "" ? callable : callable + "(" + printedArgs + ")";
		if (block == null) {
			return call;
		}
		var blockArgs = block.args == null || block.args.length == 0 ? "" : " |" + block.args.join(", ") + "|";
		if (block.body != null && block.body.length == 1) {
			switch (block.body[0]) {
				case RubyExprStatement(RubyRaise(_) | RubyBreak | RubyNext):
					// Keep control transfer visually explicit and preserve the
					// statement-shaped block used before structural lowering.
					null;
				case RubyExprStatement(value):
					var printedBody = renderExpr(value);
					if (printedBody.indexOf("\n") == -1) {
						return call + " {" + blockArgs + " " + printedBody + " }";
					}
				case _:
			}
		}
		var lines = [call + " do" + blockArgs];
		writeBody(lines, block.body, 1);
		lines.push("end");
		return lines.join("\n");
	}

	/** Prints a binary operator, or a validated native binary method, in normal Ruby infix form. **/
	static function renderBinary(op:String, left:RubyExpr, right:RubyExpr):String {
		return "("
			+ renderOperand(left, RubyPrecedence.leftOperand(op))
			+ " "
			+ op
			+ " "
			+ renderOperand(right, RubyPrecedence.rightOperand(op))
			+ ")";
	}

	/**
		Prints an expression next to an operator, as a receiver, or as a branch of
		`? :`. Every structural node delimits itself. Raw text does not, so it gets
		the parentheses that its outermost operator needs there.
	**/
	static function renderOperand(expr:RubyExpr, required:RubyLevel):String {
		return RubyPrecedence.group(renderExpr(expr), levelOf(expr), required);
	}

	static function levelOf(expr:RubyExpr):RubyLevel {
		return switch (expr) {
			case RubyRawExpr(code): RubyPrecedence.ofText(code);
			case _: Primary;
		}
	}

	static function isRubyBinaryOperatorName(name:String):Bool {
		return RUBY_BINARY_OPERATOR_METHODS.indexOf(name) != -1;
	}

	static function writeBody(lines:Array<String>, body:Array<RubyStatement>, indentLevel:Int):Void {
		if (body == null || body.length == 0) {
			lines.push(indentation(indentLevel) + "# No Ruby members emitted.");
			return;
		}
		for (statement in body) {
			writeStatement(lines, statement, indentLevel);
		}
	}

	static function printLambda(args:Array<String>, body:Array<RubyStatement>):String {
		var printedArgs = args == null ? "" : args.join(", ");
		if (body != null && body.length == 1) {
			switch (body[0]) {
				case RubyExprStatement(RubyRaise(_) | RubyBreak | RubyNext):
					null;
				case RubyExprStatement(expr):
					return "->(" + printedArgs + ") { " + renderExpr(expr) + " }";
				case _:
			}
		}
		var lines = ["->(" + printedArgs + ") do"];
		writeBody(lines, body, 1);
		lines.push("end");
		return lines.join("\n");
	}

	static function printCallableLambda(args:Array<RubyMethodParameter>, body:Array<RubyStatement>):String {
		var printedArgs = printMethodParameters(args);
		if (body != null && body.length == 1) {
			switch (body[0]) {
				case RubyExprStatement(RubyRaise(_) | RubyBreak | RubyNext):
					null;
				case RubyExprStatement(expr):
					return "->(" + printedArgs + ") { " + renderExpr(expr) + " }";
				case _:
			}
		}
		var lines = ["->(" + printedArgs + ") do"];
		writeBody(lines, body, 1);
		lines.push("end");
		return lines.join("\n");
	}

	static function printBegin(body:Array<RubyStatement>):String {
		var lines = ["begin"];
		writeBody(lines, body, 1);
		lines.push("end");
		return lines.join("\n");
	}

	static function printBeginRescue(body:Array<RubyStatement>, rescues:Array<RubyRescueClause>):String {
		var lines = ["begin"];
		writeBody(lines, body, 1);
		for (rescue in rescues) {
			var header = "rescue " + rescue.exceptionClasses.join(", ");
			if (rescue.binding != null) {
				header += " => " + rescue.binding;
			}
			lines.push(header);
			writeBody(lines, rescue.body, 1);
		}
		lines.push("end");
		return lines.join("\n");
	}

	static function printRaise(exception:Null<RubyExpr>):String {
		return exception == null ? "raise" : "raise " + renderExpr(exception);
	}

	static function printCase(scrutinee:Null<RubyExpr>, branches:Array<RubyCaseBranch>, defaultBody:Null<Array<RubyStatement>>):String {
		var lines = [scrutinee == null ? "case" : "case " + renderExpr(scrutinee)];
		for (branch in branches) {
			lines.push("when " + [for (value in branch.values) renderExpr(value)].join(", "));
			writeBody(lines, branch.body, 1);
		}
		if (defaultBody != null) {
			lines.push("else");
			writeBody(lines, defaultBody, 1);
		}
		lines.push("end");
		return lines.join("\n");
	}

	static function indentation(level:Int):String {
		var out = "";
		for (_ in 0...level) {
			out += "  ";
		}
		return out;
	}

	static function quoteRubyString(value:String):String {
		return RubyStringLiteral.quote(value);
	}

	static function rubySymbol(value:String):String {
		return isSimpleRubySymbol(value) ? ":" + value : ":" + quoteRubyString(value);
	}

	static function isSimpleRubyLabel(value:String):Bool {
		return value != null && ~/^[A-Za-z_][A-Za-z0-9_]*$/.match(value);
	}

	static function isSimpleRubySymbol(value:String):Bool {
		if (value == null || value.length == 0) {
			return false;
		}
		var first = value.charCodeAt(0);
		if (first == "@".code) {
			return isRubyVariableSymbol(value);
		}
		if (!isRubyIdentStart(first)) {
			return false;
		}
		var limit = value.length;
		var last = value.charAt(value.length - 1);
		if (last == "!" || last == "?" || last == "=") {
			limit--;
		}
		for (i in 1...limit) {
			if (!isRubyIdentPart(value.charCodeAt(i))) {
				return false;
			}
		}
		return true;
	}

	/**
		True for the name of an instance or class variable, `@name` or `@@name`,
		which Ruby writes as a bare symbol (`:@name`). Such a symbol takes no
		`?`, `!`, or `=` suffix.
	**/
	static function isRubyVariableSymbol(value:String):Bool {
		var start = StringTools.startsWith(value, "@@") ? 2 : 1;
		if (start >= value.length || !isRubyIdentStart(value.charCodeAt(start))) {
			return false;
		}
		for (i in start + 1...value.length) {
			if (!isRubyIdentPart(value.charCodeAt(i))) {
				return false;
			}
		}
		return true;
	}

	static function isRubyIdentStart(code:Int):Bool {
		return code == 95 || (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
	}

	static function isRubyIdentPart(code:Int):Bool {
		return isRubyIdentStart(code) || (code >= 48 && code <= 57);
	}

	static function isRubyWriterName(value:String):Bool {
		return value != null && ~/^[A-Za-z_][A-Za-z0-9_]*=$/.match(value);
	}

	static function normalizeFloatLiteral(value:String):String {
		if (value == null || value.length == 0) {
			return "0.0";
		}
		// Haxe accepts `.5` and `5.`; Ruby needs a digit on both sides of the point.
		var literal = StringTools.startsWith(value, ".") ? "0" + value : value;
		return StringTools.endsWith(literal, ".") ? literal + "0" : literal;
	}

	static function splitCodeLines(code:String):Array<String> {
		return normalizeLineEndings(code).split("\n");
	}

	static function normalizeLineEndings(code:String):String {
		return StringTools.replace(code == null ? "" : code, "\r\n", "\n").split("\r").join("\n");
	}
}
