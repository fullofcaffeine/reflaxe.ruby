package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypeTools;
#end
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyMethodParameter;
import reflaxe.ruby.ast.RubyAST.RubyStatement;

/**
	Owns the Ruby shape of Haxe optional and default arguments.

	Haxe and Ruby disagree on when a default applies. A Ruby default parameter is
	used only when the caller omits the argument. Haxe uses the default whenever
	the received value is `null`: the typer itself writes `null` for a skipped
	middle argument (`f(1, "d")` becomes `f(1, null, null, "d")`), and a nullable
	runtime value can carry `null` into a default parameter too.

	The contract is the same for methods, constructors, local functions,
	function expressions, and Rails scopes:

	- every optional parameter is a Ruby optional parameter, so a shorter call
	  passes the strict arity check of a method or a lambda; and
	- every parameter with a non-null default also gets one entry statement,
	  `name = default if name.nil?`, so an explicit `nil` receives the default.

	The block of a Ruby method call (`items.each { |x| ... }`) gets the entry
	statement only (`blockGuards`). Ruby passes nil for each argument that `yield`
	leaves out, so the statement is enough, and `|x|` keeps the arity that a Ruby
	library reads (`ActiveSupport::Notifications.subscribe` selects what it passes
	by that arity).

	The Ruby signature keeps the default value, so Ruby callers and
	`Method#parameters` still see an ordinary optional parameter. `RubyCompiler`
	decides names and compiles the default constants; this service only builds
	structural RubyAST from those results. The typed-function entry point exists
	only in compiler builds, so the AST printer tests can load `nilGuards` alone.
**/
class RubyDefaultArguments {
	/**
		Returns the entry statements that apply a default to an explicit `nil`.

		Only positional optional parameters take part. A `nil` default needs no
		statement, and keyword parameters keep their own presence contract.
	**/
	public static function nilGuards(parameters:Array<RubyMethodParameter>):Array<RubyStatement> {
		var guards:Array<RubyStatement> = [];
		for (parameter in parameters) {
			switch (parameter) {
				case RubyOptionalParameter(_, RubyNil):
				case RubyOptionalParameter(name, defaultValue):
					guards.push(RubyAssignIfNil(name, defaultValue));
				case _:
			}
		}
		return guards;
	}

	#if (macro || reflaxe_runtime)
	/** The entry statements of the block of an inline Haxe function; `names` holds the Ruby name of each argument in order. **/
	public static function blockGuards(fn:TFunc, names:Array<String>, compileDefault:TypedExpr->RubyExpr):Array<RubyStatement> {
		return nilGuards([
			for (index => arg in fn.args)
				if (arg.value != null) RubyOptionalParameter(names[index], compileDefault(arg.value))
		]);
	}

	/**
		Builds the lambda for a Haxe local function or function expression.

		`TFunc` records the default constant of each argument but not whether the
		argument is optional, so optionality comes from the function type. A
		function with only required arguments keeps the plain `RubyLambda` form.
		`names` holds the Ruby local name of each argument in order, and `body`
		is the already-lowered function body.
	**/
	public static function functionValue(fn:TFunc, type:Type, names:Array<String>, compileDefault:TypedExpr->RubyExpr, body:Array<RubyStatement>):RubyExpr {
		var typedArgs = switch (TypeTools.follow(type)) {
			case TFun(args, _) if (args.length == fn.args.length): args;
			case _: null;
		}
		var parameters:Array<RubyMethodParameter> = [];
		var plain = true;
		for (index => arg in fn.args) {
			var name = names[index];
			if (RubyCallableShape.isRestType(arg.v.t)) {
				plain = false;
				parameters.push(RubyRestParameter(name));
			} else if (arg.value != null || (typedArgs != null && typedArgs[index].opt)) {
				plain = false;
				parameters.push(RubyOptionalParameter(name, arg.value == null ? RubyNil : compileDefault(arg.value)));
			} else {
				parameters.push(RubyRequiredParameter(name));
			}
		}
		return plain ? RubyLambda(names, body) : RubyCallableLambda(parameters, nilGuards(parameters).concat(body));
	}
	#end
}
