package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.compiler.RubyMetadataLiterals.hasMeta;
import reflaxe.ruby.compiler.RubyMetadataLiterals.metaStringValue;
import reflaxe.ruby.compiler.RubyMetadataLiterals.staticCallInfo;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.naming.RubyNaming;

/** One `test`, `setup`, or `teardown` block of a generated Rails test file. **/
typedef RailsTestDecl = {
	kind:String,
	description:Null<String>,
	body:TypedExpr,
	pos:Position
}

/**
	Reads the test declarations of a `@:railsTest` class and checks them.

	A class declares its tests in one of two forms. The canonical form is the
	compiler-erased host `@:railsTests static function define():Void`, whose
	top-level `rails.test.Dsl.test/setup/teardown` calls become Rails blocks.
	The compatibility form is one `@:test` instance method for each test. Any
	other function of the class is a helper, never a test
	(`RailsTestHelpers`).

	`RubyCompiler` lowers the typed bodies, because that shares the Ruby
	expression pipeline. This module only selects them, in file order (the
	declaration host first, then the `@:test` methods), and reports a
	malformed declaration at its Haxe position. It has no dependency on the
	compiler root.
**/
class RailsTestDeclarations {
	/**
		The blocks of the test file of `classType`, in order. An empty result
		means an error was reported: a class with no test is refused.
	**/
	public static function entries(classType:ClassType, funcFields:Array<ClassFuncData>):Array<RailsTestDecl> {
		var out:Array<RailsTestDecl> = [];
		var testDescriptions = new Map<String, Position>();
		var defineFields = [for (field in funcFields) if (hasMeta(field.field.meta, ":railsTests")) field];
		if (defineFields.length > 1) {
			Context.error("@:railsTest classes may define at most one @:railsTests declaration function.", defineFields[1].field.pos);
			return [];
		}
		if (defineFields.length == 1) {
			for (decl in railsTestDeclsFromDefine(defineFields[0])) {
				if (decl.kind == "test") {
					validateRailsTestDescription(decl.description, decl.pos, testDescriptions);
				}
				out.push(decl);
			}
		}
		for (field in funcFields) {
			if (field.expr == null
				|| field.isStatic
				|| hasMeta(field.field.meta, ":rubyExternStub")
				|| hasMeta(field.field.meta, ":railsTests")) {
				continue;
			}
			if (!hasMeta(field.field.meta, ":test")) {
				continue;
			}
			validateRailsTestMethod(field);
			var description = railsTestDescription(field);
			validateRailsTestDescription(description, field.field.pos, testDescriptions);
			out.push({
				kind: "test",
				description: description,
				body: field.expr,
				pos: field.field.pos
			});
		}
		if (out.length == 0) {
			Context.error("@:railsTest classes must define at least one @:railsTests declaration function or @:test method.", classType.pos);
		}
		return out;
	}

	static function railsTestDescription(field:ClassFuncData):String {
		var label = metaStringValue(field.field.meta, ":test");
		if (label != null) {
			return label;
		}
		var name = RubyNaming.toMethodName(field.field.name);
		if (StringTools.startsWith(name, "test_")) {
			name = name.substr("test_".length);
		}
		return StringTools.replace(name, "_", " ");
	}

	static function validateRailsTestMethod(field:ClassFuncData):Void {
		if (field.isStatic) {
			Context.error("@:test methods inside @:railsTest must be instance methods. Use @:railsTests static function define():Void for the canonical DSL.",
				field.field.pos);
		}
		if (field.args.length > 0) {
			Context.error("@:test methods inside @:railsTest must not declare parameters.", field.field.pos);
		}
	}

	static function railsTestDeclsFromDefine(field:ClassFuncData):Array<RailsTestDecl> {
		if (field.field.name != "define") {
			Context.error("@:railsTests must annotate `static function define():Void`. Use the canonical `define` host so RailsHx test declarations are easy to recognize.",
				field.field.pos);
			return [];
		}
		if (!field.isStatic) {
			Context.error("@:railsTests must annotate a static declaration function.", field.field.pos);
			return [];
		}
		if (field.args.length > 0) {
			Context.error("@:railsTests declaration functions must not declare parameters.", field.field.pos);
			return [];
		}
		if (field.expr == null) {
			Context.error("@:railsTests declaration functions must have a body.", field.field.pos);
			return [];
		}
		var entries = switch (unwrapTypedExpr(field.expr).expr) {
			case TBlock(exprs): exprs;
			case _: [field.expr];
		}
		var out:Array<RailsTestDecl> = [];
		for (entry in entries) {
			var decl = railsTestDeclFromExpr(entry);
			if (decl == null) {
				Context.error("@:railsTests functions may only contain top-level rails.test.Dsl.test/setup/teardown declarations. Move shared code into helpers or test bodies.",
					entry.pos);
			} else {
				out.push(decl);
			}
		}
		return out;
	}

	static function railsTestDeclFromExpr(expr:TypedExpr):Null<RailsTestDecl> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params):
				var info = staticCallInfo(callee);
				if (info == null || info.owner != "rails.test.Dsl") {
					null;
				} else switch (info.name) {
					case "test" if (params.length == 2):
						var body = railsTestBodyParam(params[1], "test");
						body == null ? null : {
							kind: "test",
							description: railsTestDescriptionParam(params[0], "test"),
							body: body,
							pos: expr.pos
						};
					case "setup" | "teardown" if (params.length == 1):
						var body = railsTestBodyParam(params[0], info.name);
						body == null ? null : {
							kind: info.name,
							description: null,
							body: body,
							pos: expr.pos
						};
					case _:
						Context.error("rails.test.Dsl." + info.name + " has an invalid argument shape for @:railsTests.", expr.pos);
						null;
				}
			case _:
				null;
		}
	}

	static function railsTestDescriptionParam(expr:TypedExpr, name:String):Null<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _:
				Context.error('rails.test.Dsl.$name description must be a literal string so RailsHx can generate deterministic Rails tests.', expr.pos);
				null;
		}
	}

	static function railsTestBodyParam(expr:TypedExpr, name:String):Null<TypedExpr> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TFunction(fn):
				if (fn.args.length != 0) {
					Context.error('rails.test.Dsl.$name body must be a zero-argument lambda.', expr.pos);
					null;
				} else {
					fn.expr;
				}
			case _:
				Context.error('rails.test.Dsl.$name body must be an inline zero-argument lambda, for example () -> { ... }.', expr.pos);
				null;
		}
	}

	static function validateRailsTestDescription(description:Null<String>, pos:Position, seen:Map<String, Position>):Void {
		if (description == null) {
			return;
		}
		if (description.length == 0 || StringTools.trim(description) != description) {
			Context.error("RailsHx test descriptions must be non-empty strings without leading or trailing whitespace.", pos);
			return;
		}
		if (description.indexOf("\n") != -1 || description.indexOf("\r") != -1 || description.indexOf("\t") != -1) {
			Context.error("RailsHx test descriptions must stay on one line.", pos);
			return;
		}
		if (seen.exists(description)) {
			Context.error('Duplicate RailsHx test description "$description" in the same @:railsTest class.', pos);
			return;
		}
		seen.set(description, pos);
	}
}
#end
