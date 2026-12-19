package reflaxe.ruby.compiler;

import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyMethodParameter;
import reflaxe.ruby.ast.RubyAST.RubyStatement;

/**
	Owns the Ruby methods behind a Haxe `dynamic function`.

	A Haxe `dynamic function` stays assignable after its declaration. A Ruby
	method is not a field, so the compiler writes two methods beside the
	default method `name`:

	- `__hx_dynamic_<name>_value` returns the assigned function, or the default
	  method as a `Method` when nothing was assigned. A Haxe read of the field
	  calls it.
	- `name=` stores the assigned function in `@__hx_dynamic_<name>` and
	  redefines `name` on the singleton class of the receiver, so an ordinary
	  `receiver.name(...)` call reaches the new function.

	`RubyCompiler` resolves the Ruby method name. This service builds the
	methods as structural RubyAST and does not depend back on the compiler.
**/
class RubyDynamicMethods {
	/** The name of the reader that returns the current function of the dynamic method `methodName`. **/
	public static function dynamicMethodValueName(methodName:String):String {
		return "__hx_dynamic_" + methodName + "_value";
	}

	/**
		The reader and the writer of the dynamic method `name`: instance methods,
		or with `isStatic` methods of the class object.

		The writer forwards every argument with `*args`, because the assigned
		function has the arity of the Haxe field.
	**/
	public static function accessors(name:String, isStatic:Bool):Array<RubyStatement> {
		var storage = "__hx_dynamic_" + name;
		var callable = RubyLocal("callable");
		var reader = [
			RubyReturnIf(RubyInstanceVariable(storage), RubyCall(null, "instance_variable_defined?", [RubySymbol("@" + storage)])),
			RubyExprStatement(RubyCall(null, "method", [RubySymbol(name)]))
		];
		var forward:Array<RubyCallArgument> = [RubySplatArgument(RubyLocal("args"))];
		var writer = [
			RubyAssign(RubyInstanceVariable(storage), callable),
			RubyDefineSingletonMethod(name, [RubyRestParameter("args")], [RubyExprStatement(RubyCallableCall(callable, "call", forward))])
		];
		var writerParameters:Array<RubyMethodParameter> = [RubyRequiredParameter("callable")];
		if (isStatic) {
			return [
				RubySingletonMethodDecl(dynamicMethodValueName(name), [], reader),
				RubySingletonMethodDecl(name + "=", writerParameters, writer)
			];
		}
		return [
			RubyMethodDecl(dynamicMethodValueName(name), [], reader),
			RubyMethodDecl(name + "=", writerParameters, writer)
		];
	}
}
