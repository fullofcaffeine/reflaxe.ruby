package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.ast.RubyAST.RubyStatement;

/**
	Writes `static function __init__` of a Haxe class.

	Haxe does not keep this function as a field: it removes it from the static
	fields and stores the code in `ClassType.init`. A generator that lists the
	fields never sees it, and Ruby output dropped it without a message.

	The Haxe interpreter runs the code of one class directly after the static
	variables of that class, and the classes in dependency order, where the
	code counts like a static initializer. (The JavaScript target runs every
	`__init__` first.) `RubyStaticInitOrder` follows the interpreter:
	`definition` and `call` give two parts, which go below the static
	variables at the end of the class body, or into `__hx_static_init` of a
	class with deferred initializers.

	The code is a method and not plain lines of the class body, because its
	local variables and a `return` need one.

	`RubyCompiler` owns the lowering of a function. It gives it to `reset`,
	because this module must not depend on it.
**/
class RubyClassInit {
	/** The Ruby method. Haxe code cannot name `__init__`, so nothing else calls it. **/
	public static inline final METHOD = "__hx_class_init";

	/** Artifacts that are a file without a Ruby class: a view, a migration, the routes, a test. **/
	static final WITHOUT_CLASS = [
		":railsTemplate",
		":railsMigration",
		":railsRoutes",
		":railsTest",
		":railsMailerPreview"
	];

	static var compileMethod:Null<ClassFuncData->RubyStatement> = null;

	public static function reset(compile:ClassFuncData->RubyStatement):Void {
		compileMethod = compile;
	}

	/** The code of `__init__`, or null when `type` has none or an empty one. **/
	public static function codeOf(type:ClassType):Null<TypedExpr> {
		var code = type.init;
		return code == null || code.expr.match(TBlock([])) ? null : code;
	}

	/**
		True when Ruby output has a class or module that can run the code of
		`__init__`. If not, this reports a warning: before, the code was left
		out in silence. `@:rubyNoEmit` says that a type is for the compiler only
		and needs no warning.
	**/
	public static function isWritable(type:ClassType):Bool {
		if (type.meta.has(":rubyNoEmit") || type.meta.has(":railsNoEmit")) {
			return false;
		}
		var withoutClass = Lambda.find(WITHOUT_CLASS, name -> type.meta.has(name));
		if (!type.isExtern && withoutClass == null) {
			return true;
		}
		Context.warning("`__init__` of "
			+ type.pack.concat([type.name]).join(".")
			+ " does not run in Ruby: "
			+ (withoutClass == null ? "an extern class" : "a @" + withoutClass + " class")
			+ " has no generated Ruby class. Move the code to a class that Ruby output contains.",
			type.init.pos);
		return false;
	}

	/** The method definition, for a class body. **/
	public static function definition(type:ClassType):Array<RubyStatement> {
		var code = codeOf(type);
		var compile = compileMethod;
		if (code == null || compile == null) {
			return [];
		}
		var meta:MetaAccess = {
			get: () -> [],
			extract: _ -> [],
			add: (_, _, _) -> {},
			remove: _ -> {},
			has: _ -> false
		};
		var field:ClassField = {
			name: "__init__",
			type: TFun([], Context.getType("Void")),
			isPublic: false,
			isExtern: false,
			isFinal: false,
			isAbstract: false,
			params: [],
			meta: meta,
			kind: FMethod(MethNormal),
			expr: () -> null,
			pos: code.pos,
			doc: null,
			overloads: {
				get: () -> [],
				toString: () -> "[]"
			}
		};
		var method = new ClassFuncData(type.module + "." + type.name + ".__init__", type, field, true, MethNormal, Context.getType("Void"), [], null, code);
		RubyValueReads.observeMethods([method]);
		return switch (compile(method)) {
			case RubySingletonMethodDecl(_, args, body): [
					RubyComment("Haxe `static function __init__`. It runs once, after the static variables of this class."),
					RubySingletonMethodDecl(METHOD, args, body)
				];
			case other: [other];
		}
	}

	/** The call that follows `definition`. **/
	public static function call():RubyStatement {
		return RubyExprStatement(RubyCall(null, METHOD, []));
	}
}
#end
