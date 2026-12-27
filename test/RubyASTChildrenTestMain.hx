import reflaxe.ruby.ast.RubyAST;
import reflaxe.ruby.ast.RubyASTChildren;
import reflaxe.ruby.ast.RubyASTChildren.RubyStatementChildRole;
import reflaxe.ruby.ast.RubyASTPrinter;
import reflaxe.ruby.ast.RubyASTValidator;
import reflaxe.ruby.ast.RubyRuntimePlan;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;

/**
	Proves every RubyAST child carrier participates in one exhaustive schema,
	that the read-only walk and the rebuilding map report the same children,
	and that validation of embedded subtrees runs once, with the next file.
**/
class RubyASTChildrenTestMain {
	static function main():Void {
		testExpressionChildren();
		testStatementChildren();
		testDeterministicPreorderAndRoles();
		testDeclarationPreorderAndRoles();
		testIdentityMapping();
		testMalformedRequiredCollections();
		testDeclarationValidation();
		testDeferredEmbeddedValidation();
	}

	static function testExpressionChildren():Void {
		var leaves:Array<RubyExpr> = [
			RubyNil,
			RubyBool(true),
			RubyInt("1"),
			RubyFloat("1.0"),
			RubyString("text"),
			RubySymbol("symbol"),
			RubyRegexp("a+"),
			RubyLocal("leaf"),
			RubyInstanceVariable("count"),
			RubyConstantPath("Demo::Worker"),
			RubyBreak,
			RubyNext,
			RubyRawExpr("native_value")
		];
		for (index in 0...leaves.length) {
			assertExprImmediate('expression leaf $index', leaves[index], [], []);
		}

		assertExprImmediate("array", RubyArray([local("array_a"), local("array_b")]), ["local:array_a", "local:array_b"], []);
		assertExprImmediate("hash", RubyHash([{key: "first", value: local("hash_value")}]), ["local:hash_value"], []);
		assertExprImmediate("symbol hash", RubySymbolHash([{key: "first", value: local("symbol_hash_value")}]), ["local:symbol_hash_value"], []);
		assertExprImmediate("index", RubyIndex(local("index_receiver"), local("index_value")), ["local:index_receiver", "local:index_value"], []);
		assertExprImmediate("member", RubyMember(local("member_receiver"), "value"), ["local:member_receiver"], []);
		assertExprImmediate("safe-member", RubySafeMember(local("safe_receiver"), "value"), ["local:safe_receiver"], []);
		assertExprImmediate("binary", RubyBinary("+", local("binary_left"), local("binary_right")), ["local:binary_left", "local:binary_right"], []);
		assertExprImmediate("unary", RubyUnary("!", local("unary_value")), ["local:unary_value"], []);
		assertExprImmediate("conditional", RubyConditional(local("condition"), local("then_value"), local("else_value")),
			["local:condition", "local:then_value", "local:else_value"], []);
		assertExprImmediate("begin", RubyBegin([RubyComment("begin_body")]), [], ["comment:begin_body@executable"]);
		assertExprImmediate("begin rescue", RubyBeginRescue([RubyComment("try_body")], [
			{
				exceptionClasses: ["StandardError"],
				binding: "error",
				body: [RubyComment("rescue_body")]
			}
		]), [], ["comment:try_body@executable", "comment:rescue_body@executable"]);
		assertExprImmediate("lambda", RubyLambda(["value"], [RubyComment("lambda_body")]), [], ["comment:lambda_body@executable"]);
		assertExprImmediate("callable lambda", RubyCallableLambda([
			RubyRequiredParameter("required"),
			RubyOptionalParameter("optional", local("optional_default")),
			RubyRestParameter("rest"),
			RubyRequiredKeywordParameter("requiredKeyword"),
			RubyOptionalKeywordParameter("optionalKeyword", local("keyword_default")),
			RubyKeywordRestParameter("keywords"),
			RubyBlockParameter("block")
		],
			[RubyComment("callable_lambda_body")]), ["local:optional_default", "local:keyword_default"],
			["comment:callable_lambda_body@executable"]);
		assertExprImmediate("call", RubyCall(local("call_receiver"), "visit", [local("call_arg_a"), local("call_arg_b")]),
			["local:call_receiver", "local:call_arg_a", "local:call_arg_b"], []);

		var callableArgs:Array<RubyCallArgument> = [
			RubyPositionalArgument(local("positional")),
			RubySplatArgument(local("splat")),
			RubyKeywordArgument("keyword", local("keyword")),
			RubyKeywordSplatArgument(local("keyword_splat")),
			RubyBlockPassArgument(local("block_pass"))
		];
		assertExprImmediate("callable call", RubyCallableCall(local("callable_receiver"), "visit", callableArgs, {
			args: ["item"],
			body: [RubyComment("callable_block_body")]
		}), [
			"local:callable_receiver",
			"local:positional",
			"local:splat",
			"local:keyword",
			"local:keyword_splat",
			"local:block_pass"
		], ["comment:callable_block_body@executable"]);
		assertExprImmediate("yield", RubyYield([local("yield_a"), local("yield_b")]), ["local:yield_a", "local:yield_b"], []);
		assertExprImmediate("case", RubyCase(local("scrutinee"), [
			{
				values: [local("when_a"), local("when_b")],
				body: [RubyComment("case_body")]
			}
		],
			[RubyComment("case_default")]),
			["local:scrutinee", "local:when_a", "local:when_b"], ["comment:case_body@executable", "comment:case_default@executable"]);
		// A case without a scrutinee has only its `when` conditions as expression children.
		assertExprImmediate("case without a scrutinee", RubyCase(null, [
			{
				values: [local("condition_a"), local("condition_b")],
				body: [RubyComment("condition_body")]
			}
		], null), ["local:condition_a", "local:condition_b"],
			["comment:condition_body@executable"]);
		assertExprImmediate("runtime call", RubyRuntimeCall(RubyRuntimePlan.select(RubyRuntimeHelper.ArrayResize), [local("runtime_arg")]),
			["local:runtime_arg"], []);
		assertExprImmediate("exception runtime call", RubyRuntimeCall(RubyRuntimePlan.select(RubyRuntimeHelper.ExceptionCaught), [local("exception_arg")]),
			["local:exception_arg"], []);
		assertExprImmediate("raise", RubyRaise(local("raised_value")), ["local:raised_value"], []);
		assertExprImmediate("bare raise", RubyRaise(), [], []);
	}

	static function testStatementChildren():Void {
		var leaves:Array<RubyStatement> = [
			RubyNoop,
			RubyComment("leaf"),
			RubyRawStatement("native_statement"),
			RubyAttributeDecl(RubyAttrAccessor, "count", RubyPublicMember),
			RubyVisibilityDecl(RubyProtectedMember, "bump"),
			RubyModuleMixinDecl(RubyIncludeModule, "Comparable"),
			RubyRequireDecl(RubyRequireRelativePath, "base")
		];
		for (index in 0...leaves.length) {
			assertStatementImmediate('statement leaf $index', leaves[index], [], []);
		}

		assertStatementImmediate("sequence", RubyStatementSequence([RubyComment("sequence_body")]), [], ["comment:sequence_body@executable"]);
		assertStatementImmediate("located", RubyLocated({file: "Main.hx", line: 3}, RubyComment("located_body")), [], ["comment:located_body@executable"]);
		assertStatementImmediate("module", RubyModuleDecl("Demo", [RubyComment("module_body")]), [], ["comment:module_body@declaration"]);
		assertStatementImmediate("class", RubyClassDecl("Demo", [RubyComment("class_body")]), [], ["comment:class_body@declaration"]);
		assertStatementImmediate("class with super", RubyClassDeclWithSuper("Demo", "Base", [RubyComment("super_body")]), [],
			["comment:super_body@declaration"]);
		assertStatementImmediate("singleton class", RubySingletonClassDecl([RubyComment("singleton_body")]), [], ["comment:singleton_body@declaration"]);
		assertStatementImmediate("singleton method", RubySingletonMethodDecl("build", [
			RubyOptionalParameter("optional", local("singleton_default")),
			RubyOptionalKeywordParameter("keyword", local("singleton_keyword_default"))
		],
			[RubyComment("singleton_method_body")]),
			["local:singleton_default", "local:singleton_keyword_default"], ["comment:singleton_method_body@executable"]);
		assertStatementImmediate("method", RubyMethodDecl("visit", [
			RubyOptionalParameter("optional", local("method_default")),
			RubyOptionalKeywordParameter("keyword", local("method_keyword_default"))
		],
			[RubyComment("method_body")]), ["local:method_default", "local:method_keyword_default"],
			["comment:method_body@executable"]);
		assertStatementImmediate("expression", RubyExprStatement(local("statement_expr")), ["local:statement_expr"], []);
		assertStatementImmediate("assign", RubyAssign(local("assign_target"), local("assign_value")), ["local:assign_target", "local:assign_value"], []);
		assertStatementImmediate("assign if nil", RubyAssignIfNil("default_target", local("default_value")), ["local:default_value"], []);
		assertStatementImmediate("return", RubyReturn(local("return_value")), ["local:return_value"], []);
		assertStatementImmediate("empty return", RubyReturn(), [], []);
		assertStatementImmediate("if", RubyIfStmt(local("if_condition"), [RubyComment("if_then")], [RubyComment("if_else")]), ["local:if_condition"],
			["comment:if_then@executable", "comment:if_else@executable"]);
		assertStatementImmediate("while", RubyWhileStmt(local("while_condition"), [RubyComment("while_body")]), ["local:while_condition"],
			["comment:while_body@executable"]);
		assertStatementImmediate("do while", RubyDoWhileStmt(local("do_while_condition"), [RubyComment("do_while_body")]), ["local:do_while_condition"],
			["comment:do_while_body@executable"]);
		assertStatementImmediate("break unless", RubyBreakUnless(local("break_unless_condition")), ["local:break_unless_condition"], []);
		// The condition runs before the returned value, so it is the first child.
		assertStatementImmediate("return if", RubyReturnIf(local("return_if_value"), local("return_if_condition")),
			["local:return_if_condition", "local:return_if_value"], []);
		assertStatementImmediate("declaration block", RubyDeclarationBlock("class_methods", [RubyComment("declaration_block_body")]), [],
			["comment:declaration_block_body@declaration"]);
		assertStatementImmediate("define singleton method", RubyDefineSingletonMethod("bump", [
			RubyRestParameter("args"),
			RubyOptionalParameter("limit", local("define_default"))
		],
			[RubyComment("define_body")]), ["local:define_default"], ["comment:define_body@executable"]);
	}

	static function testDeterministicPreorderAndRoles():Void {
		var file:RubyFile = {
			modulePath: ["Demo"],
			statements: [
				RubyModuleDecl("Outer", [
					RubyClassDecl("Inner", [
						RubyMethodDecl("run", [RubyOptionalParameter("limit", local("default_limit"))], [
							RubyIfStmt(local("condition"), [RubyExprStatement(RubyArray([local("then_value")]))],
								[RubyWhileStmt(local("loop_condition"), [RubyReturn(local("loop_value"))])])
						])
					])
				])
			]
		};
		var events = new Array<String>();
		RubyASTChildren.walkFilePre(file, (statement, role) -> events.push("S:" + statementToken(statement) + "@" + roleToken(role)),
			expr -> events.push("E:" + exprToken(expr)));
		eqArray("deterministic preorder", events, [
			"S:module:Outer@declaration",
			"S:class:Inner@declaration",
			"S:method:run@declaration",
			"E:local:default_limit",
			"S:if@executable",
			"E:local:condition",
			"S:expression@executable",
			"E:array",
			"E:local:then_value",
			"S:while@executable",
			"E:local:loop_condition",
			"S:return@executable",
			"E:local:loop_value"
		]);
	}

	/** Class-level declarations keep a declaration role; only method bodies are executable. **/
	static function testDeclarationPreorderAndRoles():Void {
		var file:RubyFile = {
			modulePath: ["Demo"],
			statements: [
				RubyRequireDecl(RubyRequirePath, "json"),
				RubyClassDecl("Counter", [
					RubyModuleMixinDecl(RubyIncludeModule, "Comparable"),
					RubySingletonClassDecl([RubyAttributeDecl(RubyAttrAccessor, "count", RubyPublicMember)]),
					RubyAssign(RubyInstanceVariable("count"), RubyInt("0")),
					RubySingletonMethodDecl("reset", [], [RubyAssign(RubyInstanceVariable("count"), local("zero"))]),
					RubyMethodDecl("bump", [], [RubyReturn(local("bumped"))]),
					RubyVisibilityDecl(RubyProtectedMember, "bump"),
					RubyDeclarationBlock("class_methods", [
						RubyMethodDecl("bump=", [RubyRequiredParameter("callable")], [
							RubyReturnIf(local("stored"), local("stored_condition")),
							RubyDefineSingletonMethod("bump", [RubyRestParameter("args")], [RubyExprStatement(local("forward"))])
						])
					])
				])
			]
		};
		var events = new Array<String>();
		RubyASTChildren.walkFilePre(file, (statement, role) -> events.push("S:" + statementToken(statement) + "@" + roleToken(role)),
			expr -> events.push("E:" + exprToken(expr)));
		eqArray("declaration preorder", events, [
			"S:require:json@declaration",
			"S:class:Counter@declaration",
			"S:mixin:Comparable@declaration",
			"S:singleton-class@declaration",
			"S:attribute:count@declaration",
			"S:assign@declaration",
			"E:ivar:count",
			"E:int",
			"S:singleton-method:reset@declaration",
			"S:assign@executable",
			"E:ivar:count",
			"E:local:zero",
			"S:method:bump@declaration",
			"S:return@executable",
			"E:local:bumped",
			"S:visibility:bump@declaration",
			"S:declaration-block:class_methods@declaration",
			"S:method:bump=@declaration",
			"S:return-if@executable",
			"E:local:stored_condition",
			"E:local:stored",
			"S:define-singleton-method:bump@executable",
			"S:expression@executable",
			"E:local:forward"
		]);
		eq("declaration file prints", RubyASTPrinter.printFile(file),
			'require "json"\nclass Counter\n  include Comparable\n  class << self\n    attr_accessor :count\n  end\n  @count = 0\n'
			+ '  def self.reset()\n    @count = zero\n  end\n  def bump()\n    return bumped\n  end\n  protected :bump\n'
			+ '  class_methods do\n    def bump=(callable)\n      return stored if stored_condition\n'
			+ '      define_singleton_method(:bump) do |*args|\n        forward\n      end\n    end\n  end\nend\n');
	}

	static function testIdentityMapping():Void {
		var expr = RubyCase(local("identity_scrutinee"), [
			{
				values: [RubyInt("1")],
				body: [RubyExprStatement(RubyString("one"))]
			}
		], [RubyExprStatement(RubyString("other"))]);
		var mappedExpr = RubyASTChildren.mapExprImmediate(expr, child -> child, (statement, _) -> statement);
		eq("expression identity mapping", RubyASTPrinter.printExpr(mappedExpr), RubyASTPrinter.printExpr(expr));

		var exceptionExpr = RubyBeginRescue([RubyExprStatement(RubyCall(null, "work", []))], [
			{
				exceptionClasses: ["StandardError"],
				binding: "error",
				body: [RubyExprStatement(RubyRaise(RubyLocal("error")))]
			}
		]);
		var mappedExceptionExpr = RubyASTChildren.mapExprImmediate(exceptionExpr, child -> child, (statement, _) -> statement);
		eq("exception expression identity mapping", RubyASTPrinter.printExpr(mappedExceptionExpr), RubyASTPrinter.printExpr(exceptionExpr));

		var statement = RubyMethodDecl("identity", [RubyOptionalParameter("value", RubyInt("1"))], [RubyReturn(local("value"))]);
		var mappedStatement = RubyASTChildren.mapStatementImmediate(statement, child -> child, (child, _) -> child);
		eq("statement identity mapping", printStatement(mappedStatement), printStatement(statement));

		var file:RubyFile = {modulePath: ["Identity"], statements: [RubyClassDecl("Identity", [statement])]};
		var mappedFile = RubyASTChildren.mapFileImmediate(file, (child, _) -> child);
		eq("file identity mapping", RubyASTPrinter.printFile(mappedFile), RubyASTPrinter.printFile(file));

		var declarations:Array<RubyStatement> = [
			RubySingletonClassDecl([RubyAttributeDecl(RubyAttrReader, "limit", RubyPublicMember)]),
			RubySingletonMethodDecl("limit_for", [RubyOptionalParameter("scale", RubyInt("1"))], [RubyReturn(RubyInstanceVariable("limit"))]),
			RubyAttributeDecl(RubyAttrWriter, "limit", RubyProtectedMember),
			RubyDeclarationBlock("class_methods", [
				RubyMethodDecl("limit", [], [RubyReturnIf(RubyInstanceVariable("limit"), local("ready"))])
			]),
			RubyDefineSingletonMethod("limit", [RubyRestParameter("args")], [RubyExprStatement(local("forward"))])
		];
		for (index => declaration in declarations) {
			var mapped = RubyASTChildren.mapStatementImmediate(declaration, child -> child, (child, _) -> child);
			eq('declaration identity mapping $index', printStatement(mapped), printStatement(declaration));
		}
	}

	static function testMalformedRequiredCollections():Void {
		fails("array child list", () -> RubyASTPrinter.printExpr(RubyArray(null)), "a Ruby array must have a child list");
		fails("hash child list", () -> RubyASTPrinter.printExpr(RubyHash(null)), "a Ruby hash must have a child list");
		fails("hash field", () -> RubyASTPrinter.printExpr(RubyHash([null])), "a Ruby hash field cannot be null");
		fails("statement sequence child list", () -> printStatement(RubyStatementSequence(null)), "a Ruby statement sequence must have a child list");
		fails("statement position", () -> printStatement(RubyLocated({file: "Main.hx", line: 0}, RubyNoop)), "a located statement needs a file and a line");
		fails("call argument", () -> RubyASTPrinter.printExpr(RubyCallableCall(null, "visit", [null])), "a Ruby call argument cannot be null");
		fails("method parameter", () -> printStatement(RubyMethodDecl("visit", [null], [])), "a Ruby method parameter cannot be null");
		fails("case branch", () -> RubyASTPrinter.printExpr(RubyCase(RubyNil, [null], null)), "a Ruby case branch cannot be null");
		fails("begin rescue body", () -> RubyASTPrinter.printExpr(RubyBeginRescue(null, [])), "a Ruby begin/rescue expression must have a child list");
		fails("rescue list", () -> RubyASTPrinter.printExpr(RubyBeginRescue([], null)), "a Ruby begin/rescue expression must have a child list");
		fails("empty rescue list", () -> RubyASTPrinter.printExpr(RubyBeginRescue([], [])), "must have at least one rescue arm");
		fails("null rescue arm", () -> RubyASTPrinter.printExpr(RubyBeginRescue([], [null])), "a Ruby rescue arm cannot be null");
		fails("rescue body", () -> RubyASTPrinter.printExpr(RubyBeginRescue([], [{exceptionClasses: ["StandardError"], binding: null, body: null}])),
			"a Ruby rescue arm must have a child list");
		fails("empty rescue classes", () -> RubyASTPrinter.printExpr(RubyBeginRescue([], [{exceptionClasses: [], binding: null, body: []}])),
			"must name at least one exception class");
		fails("invalid rescue class", () -> RubyASTPrinter.printExpr(RubyBeginRescue([], [{exceptionClasses: ["not_a_constant"], binding: null, body: []}])),
			"invalid rescue exception constant");
		fails("invalid rescue binding",
			() -> RubyASTPrinter.printExpr(RubyBeginRescue([], [{exceptionClasses: ["StandardError"], binding: "BadBinding", body: []}])),
			"invalid rescue binding local");
		fails("invalid constant path", () -> RubyASTPrinter.printExpr(RubyConstantPath("Demo.bad")), "invalid expression constant");
	}

	static function testDeclarationValidation():Void {
		var declarations:Array<RubyStatement> = [
			RubySingletonClassDecl([]),
			RubySingletonMethodDecl("nested", [], []),
			RubyAttributeDecl(RubyAttrAccessor, "nested", RubyPublicMember),
			RubyVisibilityDecl(RubyProtectedMember, "nested"),
			RubyModuleMixinDecl(RubyExtendModule, "Nested"),
			RubyDeclarationBlock("class_methods", [])
		];
		for (declaration in declarations) {
			fails("declaration in executable body: " + statementToken(declaration), () -> RubyASTPrinter.printExpr(RubyBegin([declaration])),
				"declaration reached an executable");
		}
		// Ruby allows `require` in any body, so it is not a class-body declaration.
		eq("require in executable body", RubyASTPrinter.printExpr(RubyBegin([RubyRequireDecl(RubyRequirePath, "json")])), 'begin\n  require "json"\nend');
		fails("singleton method receiver", () -> printStatement(RubySingletonMethodDecl("self.build", [], [])), "cannot contain a receiver");
		fails("singleton method parameter", () -> printStatement(RubySingletonMethodDecl("build", [null], [])), "a Ruby method parameter cannot be null");
		fails("attribute name", () -> printStatement(RubyAttributeDecl(RubyAttrReader, "ready?", RubyPublicMember)), "invalid attribute name ready?");
		fails("visibility target", () -> printStatement(RubyVisibilityDecl(RubyProtectedMember, "two words")), "invalid visibility target name");
		fails("mixin module", () -> printStatement(RubyModuleMixinDecl(RubyIncludeModule, " ")), "mixin module name cannot be empty");
		fails("require path", () -> printStatement(RubyRequireDecl(RubyRequirePath, "")), "require path name cannot be empty");
		fails("instance variable", () -> RubyASTPrinter.printExpr(RubyInstanceVariable("@count")), "invalid instance variable name @count");
		// The block of `class_methods do` declares methods, so a declaration in it is valid.
		eq("declaration in a declaration block",
			printStatement(RubyDeclarationBlock("class_methods", [RubyAttributeDecl(RubyAttrReader, "limit", RubyPublicMember)])),
			"class_methods do\n  attr_reader :limit\nend\n");
		fails("declaration block method", () -> printStatement(RubyDeclarationBlock("self.class_methods", [])), "invalid declaration block method name");
		// `define_singleton_method` runs when its enclosing method runs, so it is valid in an executable body.
		eq("define singleton method in an executable body",
			RubyASTPrinter.printExpr(RubyBegin([RubyDefineSingletonMethod("ready?", [], [RubyExprStatement(RubyBool(true))])])),
			"begin\n  define_singleton_method(:ready?) do\n    true\n  end\nend");
		fails("define singleton method in a method body",
			() -> RubyASTPrinter.printExpr(RubyBegin([RubyDefineSingletonMethod("build", [], [RubyMethodDecl("nested", [], [])])])),
			"declaration reached an executable");
		fails("define singleton method name", () -> printStatement(RubyDefineSingletonMethod("two words", [], [])), "invalid dynamically defined method name");
		fails("define singleton method parameter", () -> printStatement(RubyDefineSingletonMethod("build", [null], [])),
			"a Ruby method parameter cannot be null");
	}

	/**
		An embedded subtree is printed at once and validated with the next file,
		once: the queue is emptied before it is checked, so a later file does not
		report the same failure again.
	**/
	static function testDeferredEmbeddedValidation():Void {
		eq("embedded expression prints before validation", RubyASTPrinter.printEmbeddedExpr(RubyConstantPath("Demo.bad")), "Demo.bad");
		fails("embedded expression is validated with the next file", () -> printStatement(RubyNoop), "invalid expression constant Demo.bad");
		eq("embedded failure is reported once", printStatement(RubyNoop), "");

		var lines = RubyASTPrinter.printEmbeddedStatements([
			RubySingletonMethodDecl("reset", [], [RubyAssign(RubyInstanceVariable("count"), RubyInt("0"))])
		]);
		eq("embedded statements print as file lines", lines.join("|"), "def self.reset()|  @count = 0|end");
		RubyASTValidator.validatePending();
		RubyASTPrinter.printEmbeddedStatements([RubyExprStatement(RubyBegin([RubyMethodDecl("nested", [], [])]))]);
		fails("embedded statements are validated by the final check", () -> {
			RubyASTPrinter.validateEmbedded();
			return "";
		}, "declaration reached an executable");
		// Embedded statements keep the top-level declaration role of a file.
		RubyASTPrinter.printEmbeddedStatements([RubyAttributeDecl(RubyAttrAccessor, "count", RubyPublicMember)]);
		RubyASTPrinter.validateEmbedded();
	}

	static function assertExprImmediate(label:String, expr:RubyExpr, expectedExprs:Array<String>, expectedStatements:Array<String>):Void {
		var exprs = new Array<String>();
		var statements = new Array<String>();
		RubyASTChildren.walkExprImmediate(expr, child -> exprs.push(exprToken(child)),
			(statement, role) -> statements.push(statementToken(statement) + "@" + roleToken(role)));
		eqArray(label + " expression children", exprs, expectedExprs);
		eqArray(label + " statement children", statements, expectedStatements);
		// The rebuilding form must report the same children, interleaved in the same order.
		var walked = new Array<String>();
		var mapped = new Array<String>();
		RubyASTChildren.walkExprImmediate(expr, child -> walked.push(exprEvent(child)), (child, role) -> walked.push(statementEvent(child, role)));
		RubyASTChildren.mapExprImmediate(expr, child -> {
			mapped.push(exprEvent(child));
			return child;
		}, (child, role) -> {
			mapped.push(statementEvent(child, role));
			return child;
		});
		eqArray(label + " walk and map agree", walked, mapped);
	}

	static function assertStatementImmediate(label:String, statement:RubyStatement, expectedExprs:Array<String>, expectedStatements:Array<String>):Void {
		var exprs = new Array<String>();
		var statements = new Array<String>();
		RubyASTChildren.walkStatementImmediate(statement, child -> exprs.push(exprToken(child)),
			(child, role) -> statements.push(statementToken(child) + "@" + roleToken(role)));
		eqArray(label + " expression children", exprs, expectedExprs);
		eqArray(label + " statement children", statements, expectedStatements);
		var walked = new Array<String>();
		var mapped = new Array<String>();
		RubyASTChildren.walkStatementImmediate(statement, child -> walked.push(exprEvent(child)), (child, role) -> walked.push(statementEvent(child, role)));
		RubyASTChildren.mapStatementImmediate(statement, child -> {
			mapped.push(exprEvent(child));
			return child;
		}, (child, role) -> {
			mapped.push(statementEvent(child, role));
			return child;
		});
		eqArray(label + " walk and map agree", walked, mapped);
	}

	static function exprEvent(expr:RubyExpr):String {
		return "E:" + exprToken(expr);
	}

	static function statementEvent(statement:RubyStatement, role:RubyStatementChildRole):String {
		return "S:" + statementToken(statement) + "@" + roleToken(role);
	}

	static function local(name:String):RubyExpr {
		return RubyLocal(name);
	}

	static function roleToken(role:RubyStatementChildRole):String {
		return switch (role) {
			case DeclarationBody: "declaration";
			case ExecutableBody: "executable";
		}
	}

	static function statementToken(statement:RubyStatement):String {
		return switch (statement) {
			case RubyNoop: "noop";
			case RubyComment(text): "comment:" + text;
			case RubyRawStatement(_): "raw";
			case RubyStatementSequence(_): "sequence";
			case RubyLocated(_, _): "located";
			case RubyModuleDecl(name, _): "module:" + name;
			case RubyClassDecl(name, _): "class:" + name;
			case RubyClassDeclWithSuper(name, _, _): "class-super:" + name;
			case RubySingletonClassDecl(_): "singleton-class";
			case RubyMethodDecl(name, _, _): "method:" + name;
			case RubySingletonMethodDecl(name, _, _): "singleton-method:" + name;
			case RubyAttributeDecl(_, name, _): "attribute:" + name;
			case RubyVisibilityDecl(_, name): "visibility:" + name;
			case RubyModuleMixinDecl(_, module): "mixin:" + module;
			case RubyRequireDecl(_, path): "require:" + path;
			case RubyExprStatement(_): "expression";
			case RubyAssign(_, _): "assign";
			case RubyAssignIfNil(name, _): "assign-if-nil:" + name;
			case RubyReturn(_): "return";
			case RubyIfStmt(_, _, _): "if";
			case RubyWhileStmt(_, _): "while";
			case RubyDoWhileStmt(_, _): "do-while";
			case RubyBreakUnless(_): "break-unless";
			case RubyReturnIf(_, _): "return-if";
			case RubyDeclarationBlock(method, _): "declaration-block:" + method;
			case RubyDefineSingletonMethod(name, _, _): "define-singleton-method:" + name;
		}
	}

	static function exprToken(expr:RubyExpr):String {
		return switch (expr) {
			case RubyNil: "nil";
			case RubyBool(_): "bool";
			case RubyInt(_): "int";
			case RubyFloat(_): "float";
			case RubyString(_): "string";
			case RubySymbol(_): "symbol";
			case RubyRegexp(_): "regexp";
			case RubyLocal(name): "local:" + name;
			case RubyInstanceVariable(name): "ivar:" + name;
			case RubyConstantPath(path): "constant:" + path;
			case RubyArray(_): "array";
			case RubyHash(_): "hash";
			case RubySymbolHash(_): "symbol-hash";
			case RubyIndex(_, _): "index";
			case RubyMember(_, _): "member";
			case RubySafeMember(_, _): "safe-member";
			case RubyBinary(_, _, _): "binary";
			case RubyUnary(_, _): "unary";
			case RubyConditional(_, _, _): "conditional";
			case RubyBegin(_): "begin";
			case RubyBeginRescue(_, _): "begin-rescue";
			case RubyLambda(_, _): "lambda";
			case RubyCallableLambda(_, _): "callable-lambda";
			case RubyCall(_, name, _): "call:" + name;
			case RubyCallableCall(_, name, _, _): "callable-call:" + name;
			case RubyYield(_): "yield";
			case RubyCase(_, _, _): "case";
			case RubyRuntimeCall(_, _): "runtime-call";
			case RubyRaise(_): "raise";
			case RubyBreak: "break";
			case RubyNext: "next";
			case RubyRawExpr(_): "raw";
		}
	}

	static function printStatement(statement:RubyStatement):String {
		return RubyASTPrinter.printFile({modulePath: [], statements: [statement]});
	}

	static function eqArray(label:String, actual:Array<String>, expected:Array<String>):Void {
		eq(label, actual.join(" | "), expected.join(" | "));
	}

	static function eq(label:String, actual:String, expected:String):Void {
		if (actual != expected) {
			throw new haxe.Exception(label + ': expected "' + expected + '", got "' + actual + '"');
		}
	}

	static function fails(label:String, run:Void->String, expectedMessage:String):Void {
		try {
			run();
			throw new haxe.Exception(label + ": expected validation failure");
		} catch (error:haxe.Exception) {
			if (error.message.indexOf(expectedMessage) == -1) {
				throw new haxe.Exception(label + ': expected "' + expectedMessage + '", got "' + error.message + '"');
			}
		}
	}
}
