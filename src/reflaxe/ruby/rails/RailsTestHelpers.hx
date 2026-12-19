package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fullTypeName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.hasMeta;

/**
	The helper functions of a Haxe-authored Rails test (`@:railsTest`).

	Why: a test may call a function that its class declares: a static
	function from a `@:railsTests` block, or also an instance function from a
	`@:test` method. Earlier releases wrote only the test blocks, so the call
	named a Ruby constant or method that no file defines, and Rails raised
	NameError or NoMethodError when the test ran (haxe_ruby-5ef1.40).

	How: Rails runs each test block as an instance method of the test class.
	A helper therefore becomes what a hand-written Rails test has: a private
	instance method below the tests, also when the Haxe function is static.
	`reached` selects the functions that the tests call or take as a value,
	directly or through other helpers. A function that no test reaches is not
	written, as before. While `within` runs, `RubyCompiler` writes the class
	constant as `self` (`selfOwner`), so a call is `self.create_user(...)` and
	a function value is `self.method(:create_user)`. Ruby accepts both for a
	private method (Ruby 2.7 and later). Minitest runs only the public
	`test_*` methods, so a private helper is never a test, whatever its name.
	In an RSpec file the method is defined in the `describe` block, and its
	examples call it in the same way.

	Limits, each reported at the use with a coded error. The old output
	raised NameError or NoMethodError at that use, so no working test stops
	compiling:

	- A test class has no variables in Rails. Each test runs on a new test
	  object, and the file declares no class state. A read or write of a
	  variable of the class, static or instance, or of a `dynamic` function,
	  is an error (`RHX2026`).
	- A helper of another `@:railsTest` class is a private method of that
	  class's file, which this test cannot call (`RHX2027`).

	The class used as a value (`var c = TodoHaxeTest;`) is still not the
	test object; `RailsRuntimeConstants` warns about it as before.

	A helper gets the Ruby name of any method of the class. As in a
	hand-written Rails test, a helper named like a method of the Rails test
	case (`setup`, `message`) replaces that method.
**/
class RailsTestHelpers {
	/** The full Haxe name of the `@:railsTest` class whose file `within` lowers, or null. **/
	static var lowering:Null<String> = null;

	/**
		`self` for `classType` while `within` lowers its own test file, else
		null. In that file the class is the test object, not a constant.
	**/
	public static function selfOwner(classType:ClassType):Null<String> {
		return lowering != null && lowering == fullTypeName(classType.pack, classType.name) ? "self" : null;
	}

	/** Clears the state at the start of each build. **/
	public static function reset():Void {
		lowering = null;
	}

	/** Runs `body`, which lowers the test file of `classType`. **/
	public static function within<T>(classType:ClassType, body:() -> T):T {
		var outer = lowering;
		lowering = fullTypeName(classType.pack, classType.name);
		// Context.error aborts the build, and `reset` clears the state of the
		// next one, so restoring it after a successful body is enough.
		var result = body();
		lowering = outer;
		return result;
	}

	/** The Ruby lines that follow the test blocks: `private` and the helper methods, or nothing. **/
	public static function section(helperLines:Array<String>):Array<String> {
		return helperLines.length == 0 ? [] : ["private"].concat(helperLines);
	}

	/**
		The functions of `classType` that the test bodies `roots` reach, in
		source order. Reports each use of a variable of the class and each use
		of a helper of another test class.
	**/
	public static function reached(classType:ClassType, funcFields:Array<ClassFuncData>, roots:Array<TypedExpr>):Array<ClassFuncData> {
		var owner = fullTypeName(classType.pack, classType.name);
		var helpers = new Map<String, ClassFuncData>();
		for (field in funcFields) {
			if (field.expr != null && !hasMeta(field.field.meta, ":rubyExternStub") && !hasMeta(field.field.meta, ":railsTests")) {
				helpers.set(memberKey(field.isStatic, field.field.name), field);
			}
		}
		var found = new Map<String, Bool>();
		var pending = roots.copy();
		function use(target:ClassType, field:ClassField, isStatic:Bool, pos:Position):Void {
			var targetName = fullTypeName(target.pack, target.name);
			if (targetName != owner) {
				if (!target.isExtern && target.meta.has(":railsTest")) {
					Context.error(RailsDiagnosticText.testHelperOfOtherClass(targetName + "." + field.name, classType.name), pos);
				}
				return;
			}
			switch (field.kind) {
				case FMethod(MethNormal | MethInline):
					var key = memberKey(isStatic, field.name);
					var helper = helpers.get(key);
					if (helper != null && !found.exists(key)) {
						found.set(key, true);
						pending.push(helper.expr);
					}
				case FMethod(MethMacro):
				case FMethod(MethDynamic):
					Context.error(RailsDiagnosticText.testClassVariable("Dynamic function", classType.name + "." + field.name), pos);
				case FVar(_, _):
					Context.error(RailsDiagnosticText.testClassVariable(isStatic ? "Static variable" : "Instance variable",
						classType.name + "." + field.name), pos);
			}
		}
		function visit(expr:TypedExpr):Void {
			switch (expr.expr) {
				case TField(receiver, FStatic(classRef, fieldRef)):
					use(classRef.get(), fieldRef.get(), true, expr.pos);
					// The class here only owns the member; it is not a value.
					if (!receiver.expr.match(TTypeExpr(_))) {
						visit(receiver);
					}
					return;
				case TTypeExpr(moduleType = TClassDecl(classRef)) if (fullTypeName(classRef.get().pack, classRef.get().name) == owner):
					// The class as a value is still not the test object. This runs
					// before `within`, so `RailsRuntimeConstants` reports it as before.
					RailsRuntimeConstants.requireConstant(moduleType, expr.pos);
				case TField(_, FInstance(classRef, _, fieldRef)):
					use(classRef.get(), fieldRef.get(), false, expr.pos);
				case TField(_, FClosure(closureOwner, fieldRef)) if (closureOwner != null):
					use(closureOwner.c.get(), fieldRef.get(), false, expr.pos);
				case _:
			}
			TypedExprTools.iter(expr, visit);
		}
		while (pending.length > 0) {
			visit(pending.shift());
		}
		return [
			for (field in funcFields)
				if (found.exists(memberKey(field.isStatic, field.field.name))) field
		];
	}

	static function memberKey(isStatic:Bool, name:String):String {
		return (isStatic ? "static " : "") + name;
	}
}
#end
