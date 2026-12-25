import reflaxe.ruby.ast.RubyAST;
import reflaxe.ruby.ast.RubyASTPrinter;
import reflaxe.ruby.ast.RubyPrecedence;
import reflaxe.ruby.ast.RubyPrintedLines;
import reflaxe.ruby.ast.RubyStringLiteral;
import reflaxe.ruby.ast.RubySymbolLiteral;
import reflaxe.ruby.ast.RubyRuntimePlan;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeIntent;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeUse;
import reflaxe.ruby.compiler.RubyDefaultArguments;
import reflaxe.ruby.compiler.RubyDynamicMethods;
import reflaxe.ruby.compiler.RubyInt32Lowering;
import reflaxe.ruby.compiler.RubyLoopLowering;
import reflaxe.ruby.compiler.RubyNumericLowering;
import reflaxe.ruby.compiler.RubyPlaceLowering;
import reflaxe.ruby.compiler.RubyStringLowering;
import reflaxe.ruby.rails.RailsActiveRecordResultLowering.RailsActiveRecordGroupCountKeyKind;
import reflaxe.ruby.rails.RailsActiveRecordResultLowering;
import reflaxe.ruby.rails.RailsQueryColumns;
import reflaxe.ruby.rails.RailsQueryRows;

/** Verifies that structured callable nodes own Ruby ABI punctuation and layout. **/
class RubyASTPrinterTestMain {
	/** Raw text keeps its grouping next to an operator and as a receiver. Structural nodes delimit themselves. **/
	static function rawTextGrouping():Void {
		var either = RubyRawExpr("a || b");
		eq("raw operand of a prefix operator", RubyASTPrinter.printExpr(RubyUnary("!", either)), "(!(a || b))");
		eq("raw left operand", RubyASTPrinter.printExpr(RubyBinary("&&", either, RubyLocal("c"))), "((a || b) && c)");
		eq("raw right operand", RubyASTPrinter.printExpr(RubyBinary("-", RubyLocal("c"), RubyRawExpr("a - b"))), "(c - (a - b))");
		eq("raw operand that binds tighter", RubyASTPrinter.printExpr(RubyBinary("+", RubyRawExpr("a * b"), RubyLocal("c"))), "(a * b + c)");
		eq("raw receiver", RubyASTPrinter.printExpr(RubyCall(either, "to_s", [])), "(a || b).to_s()");
		eq("raw member receiver", RubyASTPrinter.printExpr(RubyMember(either, "to_s")), "(a || b).to_s");
		eq("raw safe member receiver", RubyASTPrinter.printExpr(RubySafeMember(either, "to_f")), "(a || b)&.to_f");
		eq("raw index receiver", RubyASTPrinter.printExpr(RubyIndex(either, RubyRawExpr("x + 1"))), "(a || b)[x + 1]");
		eq("raw argument", RubyASTPrinter.printExpr(RubyCall(null, "call", [either])), "call(a || b)");
		eq("raw condition", RubyASTPrinter.printExpr(RubyConditional(RubyRawExpr("a = b"), either, RubyNil)), "((a = b) ? a || b : nil)");
		eq("sign of a number", RubyASTPrinter.printExpr(RubyUnary("-", RubyInt("2"))), "(-2)");
		eq("sign before a call on a number", RubyASTPrinter.printExpr(RubyUnary("-", RubyCall(RubyInt("2"), "abs", []))), "(-(2.abs()))");

		var required = Primary;
		for (receiver in [
			"a.b(c + d)[e || f]",
			"\"#{a + \"b\"} c\"",
			"::A::B.c?",
			"(a || b)",
			"xs.map { |x| x + 1 }.first",
			"-1",
			"@a",
			":name",
			"a&.b",
			"flash[:alert].present?",
			"(v).to_s.gsub(/[\\s,(]/) { |c| \"%\" + c }",
			"->(x) { x + 1 }"
		]) {
			eq("raw receiver without parentheses", RubyPrecedence.groupText(receiver, required), receiver);
		}
		for (loose in [
			"a + b",
			"!a",
			"-a",
			"-1.5.abs",
			"a ? b : c",
			"a = b",
			"a if b",
			"not a",
			"foo a, b",
			"a..b",
			"a and b",
			"items.each do |x|\n  x\nend",
			"a <=> b"
		]) {
			eq("raw text that needs parentheses", RubyPrecedence.groupText(loose, required), "(" + loose + ")");
		}

		for (sides in [
			{before: "", after: "", level: Opaque},
			{before: "", after: ".count", level: Primary},
			{before: "call(", after: ", 1)", level: Opaque},
			{before: "call(x, ", after: ")", level: Opaque},
			{before: "x && ", after: "", level: RubyPrecedence.rightOperand("&&")},
			{before: "", after: " || x", level: RubyPrecedence.leftOperand("||")},
			{before: "x[", after: "]", level: Opaque},
			{before: "!", after: "", level: Primary}
		]) {
			eq("placeholder in " + sides.before + "{0}" + sides.after, Std.string(RubyPrecedence.placeholder(sides.before, sides.after)),
				Std.string(sides.level));
		}
	}

	static function main():Void {
		var parameters:Array<RubyMethodParameter> = [
			RubyRequiredParameter("value"),
			RubyOptionalParameter("limit", RubyInt("2")),
			RubyRestParameter("items"),
			RubyRequiredKeywordParameter("name"),
			RubyOptionalKeywordParameter("active", RubyBool(true)),
			RubyKeywordRestParameter("options"),
			RubyBlockParameter("block")
		];
		var method = RubyMethodDecl("visit", parameters, [RubyExprStatement(RubyYield([RubyLocal("value")]))]);
		eq("structured method", printStatement(method), "def visit(value, limit = 2, *items, name:, active: true, **options, &block)\n  yield(value)\nend\n");
		eq("zero-argument yield", RubyASTPrinter.printExpr(RubyYield([])), "yield");
		eq("structured index", RubyASTPrinter.printExpr(RubyIndex(RubyLocal("values"), RubyInt("1"))), "values[1]");
		eq("structured member", RubyASTPrinter.printExpr(RubyMember(RubyLocal("color"), "__hx_index")), "color.__hx_index");
		rawTextGrouping();
		sourcePositions();
		eq("nested constant path", RubyASTPrinter.printExpr(RubyConstantPath("Main::Worker")), "Main::Worker");
		eq("absolute constant path", RubyASTPrinter.printExpr(RubyConstantPath("::Math::PI")), "::Math::PI");
		eq("simple symbol", RubyASTPrinter.printExpr(RubySymbol("ready")), ":ready");
		eq("bang symbol", RubyASTPrinter.printExpr(RubySymbol("save!")), ":save!");
		eq("predicate symbol", RubyASTPrinter.printExpr(RubySymbol("ready?")), ":ready?");
		eq("writer symbol", RubyASTPrinter.printExpr(RubySymbol("name=")), ":name=");
		eq("quoted symbol", RubyASTPrinter.printExpr(RubySymbol("two words")), ":\"two words\"");
		// The name of an instance or class variable is a bare symbol; it takes no `?`, `!`, or `=` suffix.
		eq("instance-variable symbol", RubyASTPrinter.printExpr(RubySymbol("@count")), ":@count");
		eq("class-variable symbol", RubyASTPrinter.printExpr(RubySymbol("@@count")), ":@@count");
		eq("quoted instance-variable predicate symbol", RubyASTPrinter.printExpr(RubySymbol("@ready?")), ":\"@ready?\"");
		eq("quoted instance-variable digit symbol", RubyASTPrinter.printExpr(RubySymbol("@1st")), ":\"@1st\"");
		eq("quoted bare sigil symbol", RubyASTPrinter.printExpr(RubySymbol("@")), ":\"@\"");
		eq("quoted triple sigil symbol", RubyASTPrinter.printExpr(RubySymbol("@@@count")), ":\"@@@count\"");
		eq("text symbol literal matches the printer", RubySymbolLiteral.rubySymbolLiteral("@count") + " " + RubySymbolLiteral.rubySymbolLiteral("@ready?"),
			":@count :\"@ready?\"");
		eq("escaped symbol", RubyASTPrinter.printExpr(RubySymbol("line\n\"quoted\"")), ":\"line\\n\\\"quoted\\\"\"");
		eq("terminal newline symbol", RubyASTPrinter.printExpr(RubySymbol("ready\n")), ":\"ready\\n\"");
		eq("terminal carriage-return symbol", RubyASTPrinter.printExpr(RubySymbol("ready\r")), ":\"ready\\r\"");
		eq("non-interpolating symbol", RubyASTPrinter.printExpr(RubySymbol("#{danger}")), ":\"\\#{danger}\"");
		eq("non-interpolating instance-variable symbol", RubyASTPrinter.printExpr(RubySymbol("#@danger")), ":\"\\#@danger\"");
		var globalInterpolation = "#" + "$" + "danger";
		eq("non-interpolating global-variable symbol", RubyASTPrinter.printExpr(RubySymbol(globalInterpolation)), ":\"\\#" + "$" + "danger\"");
		eq("non-interpolating string", RubyASTPrinter.printExpr(RubyString("#{danger}")), "\"\\#{danger}\"");
		eq("regexp literal", RubyASTPrinter.printExpr(RubyRegexp("\\A[\\t-\\r ]+")), "/\\A[\\t-\\r ]+/");
		eq("regexp literal with an escaped slash", RubyASTPrinter.printExpr(RubyRegexp("a\\/b")), "/a\\/b/");
		// The shared escaper is the single owner of Ruby string-literal quoting.
		// Only interpolation prefixes are escaped, so a plain `#` stays idiomatic.
		eq("shared escaper: interpolation prefixes", RubyStringLiteral.quote("a #{b} #@c #" + "$d # e"), "\"a \\#{b} \\#@c \\#" + "$d # e\"");
		eq("shared escaper: quotes, backslash and control characters", RubyStringLiteral.quote("q\" b\\ n\n r\r t\t"), "\"q\\\" b\\\\ n\\n r\\r t\\t\"");
		eq("shared escaper: null is the empty string", RubyStringLiteral.quote(null), "\"\"");
		eq("shared escaper: %> is ordinary Ruby outside ERB", RubyStringLiteral.quote("100%>"), "\"100%>\"");
		// Inside an ERB tag the first `%>` ends the tag, even in a Ruby string.
		eq("shared escaper: %> is neutralized inside ERB tags", RubyStringLiteral.withErbTagSafety(() -> RubyStringLiteral.quote("100%> -%>")),
			"\"100%\\> -%\\>\"");
		eq("shared escaper: ERB scope covers the AST printer", RubyStringLiteral.withErbTagSafety(() -> RubyASTPrinter.printExpr(RubySymbol("a%>b"))),
			":\"a%\\>b\"");
		eq("shared escaper: ERB scope ends", RubyStringLiteral.inErbTag() ? "open" : "closed", "closed");
		// No `catch` sees `Context.error`, so a scope can stay open when a build stops.
		RubyStringLiteral.withErbTagSafety(() -> {
			try {
				RubyStringLiteral.withErbTagSafety(() -> throw new haxe.Exception("inner"));
			} catch (error:haxe.Exception) {}
			eq("shared escaper: an exception ends the inner ERB scope only", RubyStringLiteral.quote("%>"), "\"%\\>\"");
			RubyStringLiteral.reset();
			eq("shared escaper: reset ends every ERB scope", RubyStringLiteral.quote("%>"), "\"%>\"");
		});
		eq("shared escaper: a scope restores the state before it", RubyStringLiteral.inErbTag() ? "open" : "closed", "closed");
		eq("html attribute: text value", RubyStringLiteral.escapeHtmlAttribute("\"q\" <b> & <%= x %> &amp;", false),
			"&quot;q&quot; &lt;b&gt; &amp; &lt;%= x %&gt; &amp;amp;");
		eq("html attribute: markup source keeps character references",
			RubyStringLiteral.escapeHtmlAttribute("Tom &amp; Jerry &#39; &#x27; &bogus & \"q\" <%", true),
			"Tom &amp; Jerry &#39; &#x27; &amp;bogus &amp; &quot;q&quot; &lt;%");
		eq("markup text: ERB opener is neutralized", RubyStringLiteral.neutralizeErbInMarkupText("a <%= x %> <b>"), "a &lt;%= x %> <b>");
		// Adjacent nodes are joined, so a trailing `<` could meet a next node's `%`.
		eq("markup text: trailing < is neutralized", RubyStringLiteral.neutralizeErbInMarkupText("a <"), "a &lt;");
		eq("markup text: inner < stays markup", RubyStringLiteral.neutralizeErbInMarkupText("a < b"), "a < b");
		// Ruby regex literals interpolate like double-quoted strings. `\#` and `\/`
		// match a literal `#` and `/`, so escaping them keeps the pattern meaning.
		eq("regex source: interpolation prefixes", RubyStringLiteral.regexSource("a#{b}#@c#" + "$|d # e#"), "a\\#{b}\\#@c\\#" + "$|d # e#");
		eq("regex source: escaped # stays as written", RubyStringLiteral.regexSource("\\#{a}"), "\\#{a}");
		eq("regex source: escaped backslash before #", RubyStringLiteral.regexSource("\\\\#{a}"), "\\\\\\#{a}");
		eq("regex source: slash", RubyStringLiteral.regexSource("a/b\\/c\\\\/d"), "a\\/b\\/c\\\\\\/d");
		eq("regex source: null is empty", RubyStringLiteral.regexSource(null), "");
		// `%` would let `<` + name open an ERB tag; framework attribute names stay valid.
		eq("markup name: % is rejected", Std.string(RubyStringLiteral.isSafeMarkupName("%`id`.display%")), "false");
		var frameworkNames = ["@click", ":class", "x-on:click", "data-id", "aria-label"];
		eq("markup name: framework attribute names are valid", frameworkNames.filter(RubyStringLiteral.isSafeMarkupName).join(" "), frameworkNames.join(" "));
		eq("structural Int32 clamp", RubyASTPrinter.printExpr(RubyInt32Lowering.clamp(RubyLocal("value"))),
			"(((value + 0x80000000) % 0x100000000) - 0x80000000)");
		eq("structural Int32 left shift", RubyASTPrinter.printExpr(RubyInt32Lowering.shiftLeft(RubyLocal("value"), RubyLocal("count"))),
			"((((value.to_i() << (count.to_i() & 31)) + 0x80000000) % 0x100000000) - 0x80000000)");
		eq("structural Int32 signed right shift", RubyASTPrinter.printExpr(RubyInt32Lowering.shiftRight(RubyLocal("value"), RubyLocal("count"))),
			"((((value + 0x80000000) % 0x100000000) - 0x80000000) >> (count.to_i() & 31))");
		eq("structural Int32 unsigned right shift", RubyASTPrinter.printExpr(RubyInt32Lowering.shiftRightUnsigned(RubyLocal("value"), RubyLocal("count"))),
			"((value.to_i() & 0xffffffff) >> (count.to_i() & 31))");
		eq("portable Haxe remainder runtime intent", RubyASTPrinter.printExpr(RubyNumericLowering.remainder(RubyLocal("left"), RubyLocal("right"))),
			"HXRuby.math_remainder(left, right)");
		eq("expression-valued compound assignment", RubyASTPrinter.printExpr(RubyNumericLowering.assignedResult(RubyLocal("value"), RubyInt("2"))),
			"begin\n  value = 2\n  value\nend");
		eq("statement sequence", printStatement(RubyStatementSequence([
			RubyAssign(RubyLocal("first"), RubyInt("1")),
			RubyAssign(RubyLocal("second"), RubyInt("2"))
		])), "first = 1\nsecond = 2\n");

		var callArgs:Array<RubyCallArgument> = [
			RubyPositionalArgument(RubyInt("1")),
			RubySplatArgument(RubyLocal("items")),
			RubyKeywordArgument("name", RubyString("ruby")),
			RubyKeywordSplatArgument(RubyLocal("options")),
			RubyBlockPassArgument(RubyLocal("callback"))
		];
		eq("structured call", RubyASTPrinter.printExpr(RubyCallableCall(RubyLocal("target"), "visit", callArgs)),
			'target.visit(1, *items, name: "ruby", **options, &callback)');
		eq("callable adapter lambda", RubyASTPrinter.printExpr(RubyCallableLambda([RubyRestParameter("haxe_args")], [
			RubyComment("Adapt positional carriers."),
			RubyExprStatement(RubyCallableCall(RubyLocal("target"), "visit", [
				RubySplatArgument(RubyLocal("haxe_args")),
				RubyBlockPassArgument(RubyLocal("block"))
			]))
		])),
			"->(*haxe_args) do\n  # Adapt positional carriers.\n  target.visit(*haxe_args, &block)\nend");

		var projected = RubyBegin([
			RubyComment("Evaluate the typed keyword carrier once."),
			RubyAssign(RubyLocal("source"), RubyCall(null, "options", [])),
			RubyAssign(RubyLocal("keywords"), RubySymbolHash([
				{
					key: "required",
					value: RubyIndex(RubyLocal("source"), RubyString("required"))
				}
			])),
			RubyIfStmt(RubyCall(RubyLocal("source"), "key?", [RubyString("optional")]), [
				RubyAssign(RubyIndex(RubyLocal("keywords"), RubySymbol("optional")), RubyIndex(RubyLocal("source"), RubyString("optional")))
			]),
			RubyExprStatement(RubyLocal("keywords"))
		]);
		eq("single-evaluation keyword projection",
			RubyASTPrinter.printExpr(RubyCallableCall(RubyLocal("target"), "configure", [RubyKeywordSplatArgument(projected)])),
			'target.configure(**begin\n  # Evaluate the typed keyword carrier once.\n  source = options()\n  keywords = {required: source["required"]}\n  if source.key?("optional")\n    keywords[:optional] = source["optional"]\n  end\n  keywords\nend)');
		eq("conditional optional keyword",
			RubyASTPrinter.printExpr(RubyConditional(RubyBool(true), RubySymbolHash([{key: "optional", value: RubyNil}]), RubySymbolHash([]))),
			"(true ? {optional: nil} : {})");
		eq("structured begin", RubyASTPrinter.printExpr(RubyBegin([
			RubyAssign(RubyLocal("value"), RubyInt("1")),
			RubyExprStatement(RubyLocal("value"))
		])), "begin\n  value = 1\n  value\nend");
		eq("structured begin rescue", RubyASTPrinter.printExpr(RubyBeginRescue([RubyExprStatement(RubyCall(null, "work", []))], [
			{
				exceptionClasses: ["StandardError", "RuntimeError"],
				binding: "error",
				body: [RubyExprStatement(RubyMember(RubyLocal("error"), "message"))]
			}
		])),
			"begin\n  work()\nrescue StandardError, RuntimeError => error\n  error.message\nend");
		eq("raise expression", RubyASTPrinter.printExpr(RubyRaise(RubyCall(RubyLocal("HxException"), "new", [RubyString("boom")]))),
			'(raise HxException.new("boom"))');
		eq("raise statement", printStatement(RubyExprStatement(RubyRaise(RubyString("boom")))), 'raise "boom"\n');
		eq("bare re-raise statement", printStatement(RubyExprStatement(RubyRaise())), "raise\n");
		eq("break expression", RubyASTPrinter.printExpr(RubyBreak), "(break)");
		eq("break statement", printStatement(RubyExprStatement(RubyBreak)), "break\n");
		eq("next expression", RubyASTPrinter.printExpr(RubyNext), "(next)");
		eq("next statement", printStatement(RubyExprStatement(RubyNext)), "next\n");
		// Haxe gives a default to a received null; a `nil` default and a keyword need no statement.
		eq("default argument entry", printStatement(RubyStatementSequence(RubyDefaultArguments.nilGuards([
			RubyRequiredParameter("value"),
			RubyOptionalParameter("label", RubyNil),
			RubyOptionalParameter("limit", RubyInt("2")),
			RubyOptionalParameter("active", RubyBool(false)),
			RubyRestParameter("items"),
			RubyOptionalKeywordParameter("mode", RubyInt("1"))
		]))), "limit = 2 if limit.nil?\nactive = false if active.nil?\n");
		eq("structural for expansion",
			printStatement(RubyLoopLowering.compileFor("iterator__hx1", "value", RubyCall(null, "build_iterator", []),
				[RubyExprStatement(RubyCall(null, "consume", [RubyLocal("value")]))])),
			"iterator__hx1 = build_iterator()\nwhile iterator__hx1.has_next()\n  value = iterator__hx1.next_()\n  consume(value)\nend\n");
		eq("post-test loop",
			printStatement(RubyLoopLowering.compileWhile(RubyCall(null, "more?", []), [RubyExprStatement(RubyCall(null, "work", []))], false)),
			"begin\n  work()\nend while more?()\n");
		eq("pre-test loop", printStatement(RubyLoopLowering.compileWhile(RubyCall(null, "more?", []), [RubyExprStatement(RubyCall(null, "work", []))], true)),
			"while more?()\n  work()\nend\n");
		// A closure captures a pass local, so the loop is a block and the local is new in every pass.
		var blockLoopComment = "# Block loop, not `while`: a closure captures `item`, so each pass needs its own.\n";
		var allocatePass = (base:String) -> base + "__hx1";
		eq("pre-test block loop",
			printStatement(RubyLoopLowering.compileWhile(RubyCall(null, "more?", []), [RubyExprStatement(RubyCall(null, "work", []))], true, ["item"],
				allocatePass)),
			blockLoopComment + "0.step do\n  break unless more?()\n  work()\nend\n");
		eq("endless block loop",
			printStatement(RubyLoopLowering.compileWhile(RubyBool(true), [RubyExprStatement(RubyCall(null, "work", []))], true, ["item"], allocatePass)),
			blockLoopComment + "0.step { work() }\n");
		eq("post-test block loop",
			printStatement(RubyLoopLowering.compileWhile(RubyCall(null, "more?", []), [RubyExprStatement(RubyCall(null, "work", []))], false, ["item"],
				allocatePass)),
			blockLoopComment + "0.step do |pass__hx1|\n  break unless ((pass__hx1 == 0) || more?())\n  work()\nend\n");
		eq("structural for expansion with a captured loop variable",
			printStatement(RubyLoopLowering.compileFor("iterator__hx1", "item", RubyCall(null, "build_iterator", []),
				[RubyExprStatement(RubyCall(null, "consume", [RubyLocal("item")]))], ["item"])),
			"iterator__hx1 = build_iterator()\n" + blockLoopComment +
			"0.step do\n  break unless iterator__hx1.has_next()\n  item = iterator__hx1.next_()\n  consume(item)\nend\n");
		testPlaceLowering();
		eq("leading-dot float", RubyASTPrinter.printExpr(RubyFloat(".5")), "0.5");
		eq("negative leading-dot float", RubyASTPrinter.printExpr(RubyFloat("-.5")), "-0.5");
		eq("trailing-dot float", RubyASTPrinter.printExpr(RubyFloat("5.")), "5.0");
		eq("plain float", RubyASTPrinter.printExpr(RubyFloat("1.5")), "1.5");
		var escapeNames = (base:String) -> base;
		eq("html escape without quotes", RubyASTPrinter.printExpr(RubyStringLowering.htmlEscape(RubyLocal("text"), null, escapeNames)),
			'text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")');
		eq("html escape with quotes", RubyASTPrinter.printExpr(RubyStringLowering.htmlEscape(RubyLocal("text"), RubyBool(true), escapeNames)),
			'text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub("\\"", "&quot;").gsub("\'", "&#039;")');
		eq("html escape with a run-time flag", RubyASTPrinter.printExpr(RubyStringLowering.htmlEscape(RubyLocal("text"), RubyLocal("quotes"), escapeNames)),
			'begin\n  escaped_html = text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")\n  (quotes ? escaped_html.gsub("\\"", "&quot;").gsub("\'", "&#039;") : escaped_html)\nend');
		eq("structured case", RubyASTPrinter.printExpr(RubyCase(RubyLocal("value"), [
			{
				values: [RubyInt("1"), RubyInt("2")],
				body: [RubyExprStatement(RubyString("small"))]
			}
		],
			[RubyExprStatement(RubyString("other"))])), 'case value\nwhen 1, 2\n  "small"\nelse\n  "other"\nend');
		eq("case without a scrutinee", RubyASTPrinter.printExpr(RubyCase(null, [
			{
				values: [
					RubyBinary("==", RubyLocal("type"), RubyConstantPath("String")),
					RubyBinary("==", RubyLocal("type"), RubyConstantPath("Array"))
				],
				body: [RubyExprStatement(RubyString("core"))]
			}
		],
			[RubyExprStatement(RubyString("other"))])), 'case\nwhen (type == String), (type == Array)\n  "core"\nelse\n  "other"\nend');
		eq("typed runtime use",
			RubyASTPrinter.printExpr(RubyRuntimeCall(RubyRuntimePlan.select(RubyRuntimeHelper.ArrayResize), [RubyLocal("values"), RubyInt("3")])),
			"HXRuby.array_resize(values, 3)");
		eq("typed exception runtime use",
			RubyASTPrinter.printExpr(RubyRuntimeCall(RubyRuntimePlan.select(RubyRuntimeHelper.ExceptionWrap), [RubyLocal("error")])),
			"HxException.wrap(error)");
		eq("writer expression", RubyASTPrinter.printExpr(RubyCall(RubyLocal("target"), "value=", [RubyInt("1")])), "(target.value = 1)");
		eq("writer statement", printStatement(RubyExprStatement(RubyCall(RubyLocal("target"), "value=", [RubyInt("1")]))), "target.value = 1\n");
		eq("writer expression precedence", RubyASTPrinter.printExpr(RubyBinary("+", RubyCall(RubyLocal("target"), "value=", [RubyInt("1")]), RubyInt("2"))),
			"((target.value = 1) + 2)");
		var indexWrite = RubyCall(RubyCall(null, "attachments", []), "[]=", [RubyString("a.txt"), RubyLocal("body")]);
		eq("index writer expression", RubyASTPrinter.printExpr(indexWrite), '(attachments()["a.txt"] = body)');
		eq("index writer statement", printStatement(RubyExprStatement(indexWrite)), 'attachments()["a.txt"] = body\n');
		testDeclarations();
		eq("native binary operator", RubyASTPrinter.printExpr(RubyCall(RubyLocal("instant"), "+", [RubyFloat("60.0")])), "(instant + 60.0)");
		eq("structured native binary operator",
			RubyASTPrinter.printExpr(RubyCallableCall(RubyLocal("instant"), "-", [RubyPositionalArgument(RubyLocal("earlier"))])), "(instant - earlier)");
		var projectionOutput = RubyASTPrinter.printExpr(RailsActiveRecordResultLowering.projection(RubyCall(null, "rows", []), [
			{key: "id", place: 0, reader: PlainValue},
			{key: "title", place: 1, reader: PlainValue}
		], "projection_row", "projection_values"));
		eq("structural ActiveRecord projection", projectionOutput,
			"rows().map do |projection_row|\n  projection_values = (projection_row.is_a?(Array) ? projection_row : [projection_row])\n  {\"id\" => projection_values[0], \"title\" => projection_values[1]}\nend");
		eq("structural ActiveRecord projection receiver count", Std.string(countOccurrences(projectionOutput, "rows()")), "1");
		eq("ActiveRecord row readers", RubyASTPrinter.printExpr(RailsQueryRows.hash(RubyLocal("row"),
			[
				{key: "sum", place: 2, reader: IntValue},
				{key: "tax", place: 0, reader: FloatValue},
				{key: "average", place: 1, reader: NullableFloatValue},
				{key: "last", place: 3, reader: AttributeValue("Models::Todo", "due_on")}
			])),
			'{"sum" => row[2].to_i(), "tax" => row[0].to_f(), "average" => (row[1] && row[1].to_f()), "last" => Models::Todo.type_for_attribute(:due_on).deserialize(row[3])}');
		var selected = RailsQueryColumns.select([
			ColumnValue("customer.name"),
			ColumnValue("number"),
			ColumnValue("rep.name"),
			ColumnValue("customer.archived")
		]);
		eq("ActiveRecord joined columns", RubyASTPrinter.printExpr(RubyCallableCall(null, "pluck", selected.args)),
			"pluck(:number, customer: [:name, :archived], rep: :name)");
		eq("ActiveRecord places of joined columns", selected.places.join(","), "1,0,3,2");
		var stringCountOutput = RubyASTPrinter.printExpr(RailsActiveRecordResultLowering.groupedCount(RubyCall(null, "counts", []),
			RailsActiveRecordGroupCountKeyKind.StringKey, "entry", "map"));
		eq("structural ActiveRecord string grouped count", stringCountOutput,
			"counts().each_with_object(Haxe::Ds::StringMap.new()) { |entry, map| map.set(entry[0].to_s(), entry[1].to_i()) }");
		eq("structural ActiveRecord grouped count receiver count", Std.string(countOccurrences(stringCountOutput, "counts()")), "1");
		eq("structural ActiveRecord integer grouped count",
			RubyASTPrinter.printExpr(RailsActiveRecordResultLowering.groupedCount(RubyCall(null, "counts", []), RailsActiveRecordGroupCountKeyKind.IntKey,
				"entry", "map")),
			"counts().each_with_object(Haxe::Ds::IntMap.new()) { |entry, map| map.set(entry[0].to_i(), entry[1].to_i()) }");

		var block:RubyBlock = {
			args: ["item"],
			body: [RubyExprStatement(RubyCall(RubyLocal("item"), "to_s", []))]
		};
		eq("native block", RubyASTPrinter.printExpr(RubyCallableCall(RubyLocal("items"), "each", [], block)), "items.each { |item| item.to_s() }");
		eq("raise native block", RubyASTPrinter.printExpr(RubyCallableCall(RubyLocal("items"), "each", [], {
			args: ["item"],
			body: [RubyExprStatement(RubyRaise(RubyString("boom")))]
		})), "items.each do |item|\n  raise \"boom\"\nend");
		eq("next native block", RubyASTPrinter.printExpr(RubyCallableCall(RubyLocal("items"), "each", [], {
			args: ["item"],
			body: [RubyExprStatement(RubyNext)]
		})), "items.each do |item|\n  next\nend");

		var multilineBlock:RubyBlock = {
			args: ["item"],
			body: [
				RubyExprStatement(RubyCall(null, "prepare", [RubyLocal("item")])),
				RubyExprStatement(RubyCall(null, "finish", [RubyLocal("item")]))
			]
		};
		var returnedBlockCall = RubyMethodDecl("visit", [], [RubyReturn(RubyCallableCall(RubyLocal("items"), "each", [], multilineBlock))]);
		eq("returned multiline block", printStatement(returnedBlockCall),
			"def visit()\n  return items.each do |item|\n    prepare(item)\n    finish(item)\n  end\nend\n");

		var invalidRuntime:RubyRuntimeUse = {
			helper: RubyRuntimeHelper.ArrayResize,
			intent: RubyRuntimeIntent.ReflectionSemantics
		};
		fails("runtime intent mismatch", () -> RubyASTPrinter.printExpr(RubyRuntimeCall(invalidRuntime, [])), "requires ArraySemantics");
		var invalidExceptionRuntime:RubyRuntimeUse = {
			helper: RubyRuntimeHelper.ExceptionCaught,
			intent: RubyRuntimeIntent.TypeSemantics
		};
		fails("exception runtime intent mismatch", () -> RubyASTPrinter.printExpr(RubyRuntimeCall(invalidExceptionRuntime, [])),
			"requires ExceptionBoundarySemantics");
		for (source in ["", "a/b", "a\\\\/b", "a\nb", "#{danger}"]) {
			fails("regexp source " + source, () -> RubyASTPrinter.printExpr(RubyRegexp(source)), "regexp literal needs one-line source");
		}
		fails("declaration in expression", () -> RubyASTPrinter.printExpr(RubyBegin([RubyMethodDecl("nested", [], [RubyExprStatement(RubyNil)])])),
			"declaration reached an executable");
		fails("invalid rescue constant", () -> RubyASTPrinter.printExpr(RubyBeginRescue([], [{exceptionClasses: ["bad"], binding: null, body: []}])),
			"invalid rescue exception constant");
		checkBlockText();
	}

	/**
		The raw-text blocks of the Rails test assertions (`assert_difference(-> { ... })`)
		and `transaction`/`subscribe` calls. A stabby lambda declares its parameters in
		parentheses: `-> { |x| ... }` is not valid Ruby (haxe_ruby-jlqg.88). The typed
		assertion API takes `Void->T`, so no compiled program reaches a lambda with
		parameters yet; this pins the printer for the first one that does.
	**/
	static function checkBlockText():Void {
		eq("zero-argument lambda", RubyASTPrinter.printBlockText([], ["Todo.count()"], true), "-> { Todo.count() }");
		eq("zero-argument multi-line lambda", RubyASTPrinter.printBlockText([], ["a()", "b()"], true), "-> do\n  a()\n  b()\nend");
		eq("lambda parameter", RubyASTPrinter.printBlockText(["x"], ["x + 1"], true), "->(x) { x + 1 }");
		eq("lambda parameters, several lines", RubyASTPrinter.printBlockText(["a", "b"], ["a.call()", "b"], true), "->(a, b) do\n  a.call()\n  b\nend");
		eq("lambda parameter, return", RubyASTPrinter.printBlockText(["x"], ["return x"], true), "->(x) do\n  return x\nend");
		eq("block parameter", RubyASTPrinter.printBlockText(["x"], ["x + 1"], false), "{ |x| x + 1 }");
		eq("block parameters, several lines", RubyASTPrinter.printBlockText(["a", "b"], ["a", "b"], false), "do |a, b|\n  a\n  b\nend");
		eq("zero-argument block", RubyASTPrinter.printBlockText([], ["run()"], false), "{ run() }");
	}

	/**
		`++`/`--` evaluate the receiver and index of their target one time. Parts
		that are not safe to repeat are bound to compiler locals; a direct target
		keeps the one-line form (null tells the compiler to print it).
	**/
	static function testPlaceLowering():Void {
		var names = ["step_index", "step_previous", "step_receiver"];
		var allocate = (base:String) -> {
			eq("place local base", Std.string(names.indexOf(base) != -1), "true");
			return base;
		};
		var runtime = (helper:RubyRuntimeHelper, args:Array<RubyExpr>) -> RubyRuntimeCall(RubyRuntimePlan.select(helper), args);
		var keep = (value:RubyExpr) -> value;
		var effectful = NativePlace(RubyIndex(RubyLocal("values"), RubyCall(null, "next_index", [])));
		eq("statement step binds an effectful index", printStatement(RubyPlaceLowering.stepStatement(effectful, 1, keep, allocate, runtime)),
			"step_index = next_index()\nvalues[step_index] = (values[step_index] + 1)\n");
		eq("postfix step yields the previous value", RubyASTPrinter.printExpr(RubyPlaceLowering.stepValue(effectful, -1, keep, true, allocate, runtime)),
			"begin\n  step_index = next_index()\n  step_previous = values[step_index]\n  values[step_index] = (step_previous - 1)\n  step_previous\nend");
		eq("prefix step yields the stored value", RubyASTPrinter.printExpr(RubyPlaceLowering.stepValue(effectful, 1, keep, false, allocate, runtime)),
			"begin\n  step_index = next_index()\n  values[step_index] = (values[step_index] + 1)\nend");
		var bound = RubyAssign(RubyLocal("holder"), RubyCall(null, "build", []));
		eq("value block splices a bound postfix step",
			RubyASTPrinter.printExpr(RubyBegin(RubyPlaceLowering.blockValue([bound, RubyNoop],
				RubyPlaceLowering.stepValue(ReflectivePlace(RubyLocal("holder"), "x", RubyRuntimeHelper.ValueField), 1, keep, true, allocate, runtime)))),
			'begin\n  holder = build()\n  step_previous = HXRuby.value_field(holder, "x")\n  HXRuby.set_field(holder, "x", (step_previous + 1))\n  step_previous\nend');
		var direct = NativePlace(RubyMember(RubyLocal("counter"), "count"));
		eq("statement step keeps a direct target", printStatement(RubyPlaceLowering.stepStatement(direct, 1, keep, allocate, runtime)),
			"counter.count = (counter.count + 1)\n");
		eq("value step leaves a direct target to the compiler", Std.string(RubyPlaceLowering.stepValue(direct, 1, keep, true, allocate, runtime) == null),
			"true");
		var reflective = ReflectivePlace(RubyLocal("options"), "limit", RubyRuntimeHelper.ValueField);
		eq("reflective write", printStatement(RubyPlaceLowering.assign(reflective, RubyInt("3"), runtime)), 'HXRuby.set_field(options, "limit", 3)\n');
		eq("reflective prefix step", RubyASTPrinter.printExpr(RubyPlaceLowering.stepValue(reflective, 1, keep, false, allocate, runtime)),
			'HXRuby.set_field(options, "limit", (HXRuby.value_field(options, "limit") + 1))');
		eq("a called field is looked up as a member",
			RubyASTPrinter.printExpr(RubyPlaceLowering.calledValue(RubyPlaceLowering.read(reflective, runtime), 1, runtime)),
			'HXRuby.called_field(options, "limit", 1)');
		eq("an untyped local gets the argument count", RubyASTPrinter.printExpr(RubyPlaceLowering.calledValue(RubyLocal("callback"), 0, runtime)),
			"HXRuby.callable(callback, 0)");
		eq("reflective postfix step", RubyASTPrinter.printExpr(RubyPlaceLowering.stepValue(reflective, 1, keep, true, allocate, runtime)),
			'begin\n  step_previous = HXRuby.value_field(options, "limit")\n  HXRuby.set_field(options, "limit", (step_previous + 1))\n  step_previous\nend');
	}

	/** The printer owns the punctuation of class-level declarations: `self.`, `:name`, `class << self`, and quoted require paths. **/
	static function testDeclarations():Void {
		eq("singleton class", printStatement(RubySingletonClassDecl([RubyAttributeDecl(RubyAttrAccessor, "count", RubyPublicMember)])),
			"class << self\n  attr_accessor :count\nend\n");
		eq("singleton method", printStatement(RubySingletonMethodDecl("build", [RubyRequiredParameter("value"), RubyOptionalParameter("limit", RubyNil)], [
			RubyExprStatement(RubyCall(RubyConstantPath("Box"), "new", [RubyLocal("value"), RubyString("Box"), RubyInt("0")]))
		])), 'def self.build(value, limit = nil)\n  Box.new(value, "Box", 0)\nend\n');
		eq("attributes and visibility", printStatements([
			RubyAttributeDecl(RubyAttrAccessor, "name", RubyPublicMember),
			RubyAttributeDecl(RubyAttrReader, "count", RubyPublicMember),
			RubyAttributeDecl(RubyAttrWriter, "count", RubyProtectedMember),
			RubyAttributeDecl(RubyAttrAccessor, "secret", RubyProtectedMember),
			RubyVisibilityDecl(RubyProtectedMember, "bump"),
			RubyVisibilityDecl(RubyPublicMember, "ready?")
		]),
			"attr_accessor :name\nattr_reader :count\nprotected attr_writer :count\nprotected attr_accessor :secret\nprotected :bump\npublic :ready?\n");
		eq("module mixins", printStatements([
			RubyModuleMixinDecl(RubyIncludeModule, "Comparable"),
			RubyModuleMixinDecl(RubyPrependModule, "Audited"),
			RubyModuleMixinDecl(RubyExtendModule, "ActiveSupport::Concern")
		]), "include Comparable\nprepend Audited\nextend ActiveSupport::Concern\n");
		eq("requires", printStatements([
			RubyRequireDecl(RubyRequirePath, "json"),
			RubyRequireDecl(RubyRequireRelativePath, "../haxe/ds/string_map"),
			RubyRequireDecl(RubyRequirePath, "quoted \"#{name}\"")
		]),
			'require "json"\nrequire_relative "../haxe/ds/string_map"\nrequire "quoted \\"\\#{name}\\""\n');
		eq("instance variable", RubyASTPrinter.printExpr(RubyInstanceVariable("count")), "@count");
		eq("instance variable assignment", printStatement(RubyAssign(RubyInstanceVariable("count"), RubyCall(null, "build", []))), "@count = build()\n");
		eq("nested declarations", printStatement(RubyClassDecl("Counter", [
			RubySingletonClassDecl([RubyAttributeDecl(RubyAttrReader, "pi", RubyPublicMember)]),
			RubyAssign(RubyInstanceVariable("pi"), RubyConstantPath("::Math::PI"))
		])),
			"class Counter\n  class << self\n    attr_reader :pi\n  end\n  @pi = ::Math::PI\nend\n");
		eq("return if", printStatement(RubyReturnIf(RubyInstanceVariable("cached"), RubyCall(null, "ready?", []))), "return @cached if ready?()\n");
		eq("declaration block", printStatement(RubyDeclarationBlock("class_methods", [
			RubyMethodDecl("build", [], [RubyExprStatement(RubyCall(RubyLocal("self"), "new", []))])
		])), "class_methods do\n  def build()\n    self.new()\n  end\nend\n");
		// A method body keeps the `do ... end` form even when it is one line, and takes method parameter kinds.
		eq("define singleton method",
			printStatement(RubyDefineSingletonMethod("run", [RubyRequiredParameter("value"), RubyRestParameter("rest")],
				[RubyExprStatement(RubyLocal("value"))])),
			"define_singleton_method(:run) do |value, *rest|\n  value\nend\n");
		eq("define singleton method without parameters", printStatement(RubyDefineSingletonMethod("ready?", [], [RubyExprStatement(RubyBool(true))])),
			"define_singleton_method(:ready?) do\n  true\nend\n");
		// The reader and writer of a Haxe `dynamic function`, as the class-members snapshot shows them.
		eq("dynamic method accessors", printStatements(RubyDynamicMethods.accessors("bump", false)),
			"def __hx_dynamic_bump_value()\n  return @__hx_dynamic_bump if instance_variable_defined?(:@__hx_dynamic_bump)\n  method(:bump)\nend\n" +
			"def bump=(callable)\n  @__hx_dynamic_bump = callable\n  define_singleton_method(:bump) do |*args|\n    callable.call(*args)\n  end\nend\n");
		eq("static dynamic method accessors", printStatements(RubyDynamicMethods.accessors("decorate", true)),
			"def self.__hx_dynamic_decorate_value()\n  return @__hx_dynamic_decorate if instance_variable_defined?(:@__hx_dynamic_decorate)\n" +
			"  method(:decorate)\nend\ndef self.decorate=(callable)\n  @__hx_dynamic_decorate = callable\n" +
			"  define_singleton_method(:decorate) do |*args|\n    callable.call(*args)\n  end\nend\n");
	}

	/** The Haxe line of each printed line, `-` for none. The text never depends on the positions. **/
	static function sourcePositions():Void {
		function at(line:Int, statement:RubyStatement):RubyStatement {
			return RubyLocated({file: "Main.hx", line: line}, statement);
		}
		function call(name:String, ?body:Array<RubyStatement>):RubyExpr {
			return RubyCallableCall(null, name, [], body == null ? null : {args: [], body: body});
		}
		function lines(label:String, build:Void->Array<RubyStatement>, expected:String):Void {
			var plain = printStatements(build());
			RubyPrintedLines.record(true);
			var file:RubyFile = {modulePath: [], statements: build()};
			var found = "";
			var located = RubyASTPrinter.printFile(file,
				(_, positions) -> found = [for (position in positions) position == null ? "-" : "" + position.line].join(" "));
			RubyPrintedLines.record(false);
			eq(label + " text", located, plain);
			eq(label, found, expected);
		}
		lines("no positions", () -> [RubyExprStatement(call("a"))], "");
		lines("a method", () -> [
			RubyMethodDecl("run", [], [
				at(2, RubyNoop),
				at(3, RubyExprStatement(call("a"))),
				RubyExprStatement(call("b"))
			])
		], "2 3 - 2 -");
		lines("nested statements", () -> [
			at(1, RubyIfStmt(RubyBool(true), [at(2, RubyExprStatement(call("a"))), RubyExprStatement(call("b"))], [at(4, RubyReturn(null))]))
		], "1 2 1 1 4 1 -");
		lines("a block of the expression", () -> [
			at(1, RubyExprStatement(call("each", [at(2, RubyExprStatement(call("a"))), at(3, RubyExprStatement(call("b")))])))
		], "1 2 3 1 -");
		// Two blocks with the same text keep their order.
		lines("equal blocks", () -> [
			at(1, RubyAssign(RubyLocal("x"), RubyArray([
				call("each", [at(2, RubyExprStatement(call("a"))), at(3, RubyExprStatement(call("a")))]),
				call("each", [at(5, RubyExprStatement(call("a"))), at(6, RubyExprStatement(call("a")))])
			])))
		], "1 2 3 1 5 6 1 -");
		lines("one line", () -> [at(1, RubyExprStatement(call("each", [at(2, RubyExprStatement(call("a")))])))], "1 -");
		// Rails artifacts print a method first and put the text into the class.
		function embedded(line:Int):Array<String> {
			return RubyASTPrinter.printEmbeddedStatements([
				RubyMethodDecl("run", [], [at(line, RubyNoop), at(line + 1, RubyExprStatement(call("a")))])
			]);
		}
		lines("a text in the file", () -> [
			RubyRawStatement(["class A"].concat([for (line in embedded(2)) "  " + line]).concat(["end"]).join("\n"))
		], "- 2 3 2 - -");
		lines("the same text twice", () -> [RubyRawStatement(embedded(2).concat(embedded(7)).join("\n"))], "");
		lines("equal bodies below different heads", () -> [
			RubyRawStatement([
				for (test in [2, 7])
					for (line in RubyASTPrinter.printEmbeddedStatements([
						RubyRawStatement(['test "$test" do'].concat([
							for (line in RubyASTPrinter.printEmbeddedStatements([at(test, RubyExprStatement(call("a")))]))
								"  " + line
						]).concat(["end"]).join("\n"))
					]))
						line
			].join("\n"))
		], "- 2 - - 7 - -");
		// A Rails lowering prints a block and puts the text into its own statement.
		lines("a text in a located statement", () -> [
			at(1, RubyRawStatement(["check do"].concat([for (line in embedded(2)) "  " + line]).concat(["end"]).join("\n")))
		], "1 2 3 2 1 -");
		lines("a text in a block", () -> [
			at(1, RubyExprStatement(call("each", [
				at(5, RubyExprStatement(RubyRawExpr(embedded(2).join("\n")))),
				at(6, RubyExprStatement(call("a")))
			])))
		], "1 2 3 2 6 1 -");
		lines("a text that changed", () -> [
			RubyRawStatement([for (line in embedded(2)) StringTools.replace(line, "a()", "b()")].join("\n"))
		], "");
	}

	static function printStatement(statement:RubyStatement):String {
		return RubyASTPrinter.printFile({modulePath: [], statements: [statement]});
	}

	static function printStatements(statements:Array<RubyStatement>):String {
		return RubyASTPrinter.printFile({modulePath: [], statements: statements});
	}

	static function eq(label:String, actual:String, expected:String):Void {
		if (actual != expected) {
			throw label + ': expected "' + expected + '", got "' + actual + '"';
		}
	}

	static function countOccurrences(value:String, needle:String):Int {
		var count = 0;
		var offset = 0;
		while ((offset = value.indexOf(needle, offset)) != -1) {
			count++;
			offset += needle.length;
		}
		return count;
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
