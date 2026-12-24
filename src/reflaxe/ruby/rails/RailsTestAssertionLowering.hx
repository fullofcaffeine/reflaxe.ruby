package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyAST.RubyBlock;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

typedef RailsTestAssertionRenderers = {
	final compileExpr:TypedExpr->RubyExpr;
	final printInlineExpr:TypedExpr->String;
	final renderRubyProc:TypedExpr->String;
	final renderRubyBlock:TypedExpr->String;
	final compileBlock:TypedExpr->RubyBlock;
	final railsStatusArg:TypedExpr->Null<String>;
	final keywordArgs:TypedExpr->Array<String>;
}

/**
	Owns adapter-specific lowering for compiler-erased Rails test assertions.

	The root compiler supplies expression/block renderers because those remain
	part of the shared Ruby lowering pipeline. This module owns only the closed
	assertion-name-to-native-Rails mapping and fails closed when an assertion has
	no verified contract for the selected test adapter.
**/
class RailsTestAssertionLowering {
	public static function compile(owner:String, name:String, params:Array<TypedExpr>, adapter:RailsTestAdapter,
			renderers:RailsTestAssertionRenderers):Null<RubyExpr> {
		if (owner == "rails.test.ActionCableAssert") {
			return compileActionCable(name, params, adapter, renderers);
		}
		if (owner == "rails.test.ActiveJobAssert") {
			return compileActiveJob(name, params, adapter, renderers);
		}
		if (owner == "rails.test.ActionMailerAssert") {
			return compileActionMailer(name, params, adapter, renderers);
		}
		if (owner == "rails.test.Fixtures") {
			return compileFixture(name, params);
		}
		if (owner == "rails.test.TimeTravel") {
			return RailsTestTimeLowering.compile(name, params, renderers.compileExpr, renderers.compileBlock);
		}
		if (owner != "rails.test.Assert" && owner != "rails.test.MembershipAssert") {
			return null;
		}
		return switch (adapter) {
			case RailsMinitest: compileMinitest(name, params, renderers);
			case RailsRspec: compileRspec(name, params, renderers);
		}
	}

	/**
		A `rails.test.Dsl` declaration (`test`, `setup`, or `teardown`) that reached
		lowering. A `@:railsTests` host erases the declarations at its top level
		before lowering, so any other position is a misplaced declaration.
	**/
	public static function declarationOutsideTests(name:String, pos:Position):RubyExpr {
		Context.error("rails.test.Dsl." + name + " is a compiler-erased RailsHx test declaration and can only be used at top level inside @:railsTests.", pos);
		return RubyNil;
	}

	/**
		Rails' `stub_connection identifier: value` for `ChannelTestCase.stubConnection`.

		A channel test has only a stub connection. A channel that reads an
		identifier raises `NameError` unless the test sets it first, so the typed
		test facade needs this native call.
	**/
	public static function stubConnection(identifier:String, value:RubyExpr):RubyExpr {
		return RubyCallableCall(RubyLocal("self"), "stub_connection", [RubyKeywordArgument(identifier, value)]);
	}

	static function compileActionCable(name:String, params:Array<TypedExpr>, adapter:RailsTestAdapter, renderers:RailsTestAssertionRenderers):Null<RubyExpr> {
		if (name != "assertBroadcasts" || params.length != 3) {
			return null;
		}
		return switch (adapter) {
			case RailsMinitest:
				RubyRawExpr("assert_broadcasts(" + renderers.printInlineExpr(params[0]) + ", " + renderers.printInlineExpr(params[1]) + ") "
					+ renderers.renderRubyBlock(params[2]));
			case RailsRspec:
				Context.error("rails.test.ActionCableAssert.assertBroadcasts currently supports only the rails.minitest adapter; RailsHx has no verified RSpec ActionCable matcher contract yet.",
					params[0].pos);
				RubyNil;
		}
	}

	static function compileActiveJob(name:String, params:Array<TypedExpr>, adapter:RailsTestAdapter, renderers:RailsTestAssertionRenderers):Null<RubyExpr> {
		return switch (name) {
			case "assertEnqueuedJobs" if (params.length == 3):
				var job = renderers.printInlineExpr(params[1]);
				switch (adapter) {
					case RailsMinitest:
						RubyRawExpr("assert_enqueued_jobs(" + renderers.printInlineExpr(params[0]) + ", only: " + job + ") "
							+ renderers.renderRubyBlock(params[2]));
					case RailsRspec: expectCount("have_enqueued_job(" + job + ")", params[0], params[2], renderers);
				}
			// `rspec-rails` has no matcher for it. The method of Rails takes a block in both adapters.
			case "performEnqueuedJobs" if (params.length == 1):
				RubyRawExpr("perform_enqueued_jobs " + renderers.renderRubyBlock(params[0]));
			case _:
				null;
		}
	}

	/**
		`assertEmails` is the method of Rails in both adapters. It also sends the
		mails of `deliver_later`, but runs no other job, and `rspec-rails` has no
		matcher with that meaning.
	**/
	static function compileActionMailer(name:String, params:Array<TypedExpr>, adapter:RailsTestAdapter, renderers:RailsTestAssertionRenderers):Null<RubyExpr> {
		return switch (name) {
			case "assertEnqueuedEmails" if (adapter == RailsRspec): expectCount("have_enqueued_mail", params[0], params[1], renderers);
			case "assertEnqueuedEmails" | "assertEmails":
				var rubyName = name == "assertEmails" ? "assert_emails" : "assert_enqueued_emails";
				RubyRawExpr(rubyName + "(" + renderers.printInlineExpr(params[0]) + ") " + renderers.renderRubyBlock(params[1]));
			case _: null;
		}
	}

	/** `expect { ... }.to matcher.exactly(2).times`, and `.not_to matcher` or `.once` when the count is the literal 0 or 1. **/
	static function expectCount(matcher:String, count:TypedExpr, body:TypedExpr, renderers:RailsTestAssertionRenderers):RubyExpr {
		var expectation = switch (unwrapTypedExpr(count).expr) {
			case TConst(TInt(0)): ".not_to " + matcher;
			case TConst(TInt(1)): ".to " + matcher + ".once";
			case _: ".to " + matcher + ".exactly(" + renderers.printInlineExpr(count) + ").times";
		}
		return RubyRawExpr("expect " + renderers.renderRubyBlock(body) + expectation);
	}

	/** `todos(:one)`: Rails defines a method for each fixture file. The macro `Fixtures.fixture` has checked both names. **/
	static function compileFixture(name:String, params:Array<TypedExpr>):Null<RubyExpr> {
		if (name != "record" || params.length != 3) {
			return null;
		}
		var accessor = typedStringLiteral(params[1]);
		var label = typedStringLiteral(params[2]);
		if (accessor == null || label == null || !~/^[a-z_][a-z0-9_]*$/.match(accessor)) {
			Context.error("rails.test.Fixtures.record is made by the macro `fixture`, for example fixture(Todo, \"one\").", params[1].pos);
			return RubyNil;
		}
		return RubyCallableCall(null, accessor, [RubyPositionalArgument(RubySymbol(label))]);
	}

	/** `assert_select(selector, text: ..., count: ...)`, which rspec-rails includes in request specs too. **/
	static function assertSelect(params:Array<TypedExpr>, renderers:RailsTestAssertionRenderers):RubyExpr {
		var options = params.length < 2 ? [] : renderers.keywordArgs(unwrapTypedExpr(params[1]));
		return RubyRawExpr("assert_select(" + [renderers.printInlineExpr(params[0])].concat(options).join(", ") + ")");
	}

	/** Each case lowers the arguments only after it has chosen its form. **/
	static function compileMinitest(name:String, params:Array<TypedExpr>, renderers:RailsTestAssertionRenderers):Null<RubyExpr> {
		return switch (name) {
			// Minitest 6 refuses `assert_equal(nil, value)`.
			case "equal" | "assertEqual" if (params.length == 2 && unwrapTypedExpr(params[0]).expr.match(TConst(TNull))):
				RubyCall(null, "assert_nil", [renderers.compileExpr(params[1])]);
			case "equal" | "assertEqual":
				RubyCall(null, "assert_equal", minitestArgs(params, renderers));
			case "notEqual" | "assertNotEqual":
				RubyCall(null, "assert_not_equal", minitestArgs(params, renderers));
			case "truthy" | "assertTrue":
				RubyCall(null, "assert", minitestArgs(params, renderers));
			case "falsy" | "assertFalse":
				RubyCall(null, "assert_not", minitestArgs(params, renderers));
			case "includes" | "assertIncludes":
				RubyCall(null, "assert_includes", minitestArgs(params, renderers));
			case "notIncludes" | "assertNotIncludes":
				RubyCall(null, "assert_not_includes", minitestArgs(params, renderers));
			case "nilValue" | "assertNil":
				RubyCall(null, "assert_nil", minitestArgs(params, renderers));
			case "notNil" | "assertNotNil":
				RubyCall(null, "assert_not_nil", minitestArgs(params, renderers));
			case "assertResponse" if (params.length == 1):
				var status = renderers.railsStatusArg(params[0]);
				status == null ? RubyCall(null, "assert_response", minitestArgs(params, renderers)) : RubyCall(null, "assert_response", [RubyRawExpr(status)]);
			case "assertSelect":
				assertSelect(params, renderers);
			case "assertRaises" if (params.length == 2):
				RubyRawExpr("assert_raises(" + renderers.printInlineExpr(params[0]) + ") " + renderers.renderRubyBlock(params[1]));
			case "assertRedirectedTo":
				RubyCall(null, "assert_redirected_to", minitestArgs(params, renderers));
			case "assertDifference" if (params.length == 3):
				RubyRawExpr("assert_difference(" + renderers.renderRubyProc(params[0]) + ", " + renderers.printInlineExpr(params[1]) + ") "
					+ renderers.renderRubyBlock(params[2]));
			case "assertNoDifference" if (params.length == 2):
				RubyRawExpr("assert_no_difference(" + renderers.renderRubyProc(params[0]) + ") " + renderers.renderRubyBlock(params[1]));
			case _:
				null;
		}
	}

	static function minitestArgs(params:Array<TypedExpr>, renderers:RailsTestAssertionRenderers):Array<RubyExpr> {
		return [for (param in params) renderers.compileExpr(param)];
	}

	static function compileRspec(name:String, params:Array<TypedExpr>, renderers:RailsTestAssertionRenderers):Null<RubyExpr> {
		return switch (name) {
			case "equal" | "assertEqual" if (params.length == 2):
				RubyRawExpr("expect(" + renderers.printInlineExpr(params[1]) + ").to eq(" + renderers.printInlineExpr(params[0]) + ")");
			case "notEqual" | "assertNotEqual" if (params.length == 2):
				RubyRawExpr("expect(" + renderers.printInlineExpr(params[1]) + ").not_to eq(" + renderers.printInlineExpr(params[0]) + ")");
			case "truthy" | "assertTrue" if (params.length == 1):
				RubyRawExpr("expect(" + renderers.printInlineExpr(params[0]) + ").to be_truthy");
			case "falsy" | "assertFalse" if (params.length == 1):
				RubyRawExpr("expect(" + renderers.printInlineExpr(params[0]) + ").to be_falsey");
			case "includes" | "assertIncludes" if (params.length == 2):
				RubyRawExpr("expect(" + renderers.printInlineExpr(params[0]) + ").to include(" + renderers.printInlineExpr(params[1]) + ")");
			case "notIncludes" | "assertNotIncludes" if (params.length == 2):
				RubyRawExpr("expect(" + renderers.printInlineExpr(params[0]) + ").not_to include(" + renderers.printInlineExpr(params[1]) + ")");
			case "nilValue" | "assertNil" if (params.length == 1):
				RubyRawExpr("expect(" + renderers.printInlineExpr(params[0]) + ").to be_nil");
			case "notNil" | "assertNotNil" if (params.length == 1):
				RubyRawExpr("expect(" + renderers.printInlineExpr(params[0]) + ").not_to be_nil");
			case "assertResponse" if (params.length == 1):
				var status = renderers.railsStatusArg(params[0]);
				RubyRawExpr("expect(response).to have_http_status(" + (status == null ? renderers.printInlineExpr(params[0]) : status) + ")");
			case "assertSelect":
				assertSelect(params, renderers);
			case "assertRaises" if (params.length == 2):
				RubyRawExpr("expect " + renderers.renderRubyBlock(params[1]) + ".to raise_error(" + renderers.printInlineExpr(params[0]) + ")");
			case "assertRedirectedTo" if (params.length == 1):
				RubyRawExpr("expect(response).to redirect_to(" + renderers.printInlineExpr(params[0]) + ")");
			case "assertDifference" if (params.length == 3):
				RubyRawExpr("expect " + renderers.renderRubyBlock(params[2]) + ".to change " + renderers.renderRubyBlock(params[0]) + ".by("
					+ renderers.printInlineExpr(params[1]) + ")");
			case "assertNoDifference" if (params.length == 2):
				RubyRawExpr("expect " + renderers.renderRubyBlock(params[1]) + ".not_to change " + renderers.renderRubyBlock(params[0]));
			case _:
				null;
		}
	}
}
#end
