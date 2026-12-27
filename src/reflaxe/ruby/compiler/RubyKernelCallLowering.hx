package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyASTChildren;
import reflaxe.ruby.naming.RubyNaming;

/**
	Owns the receiver decision for the `Kernel` methods the compiler emits on
	its own: `puts`, `print`, `exit`, `raise`, and the `require_relative` in a
	class body. A Haxe function is `->(x) { ... }`, which is syntax, and the
	Rails lowerings emit no other `Kernel` call.

	Ruby resolves a receiverless call on `self` first. A Haxe class that declares
	a member with one of those names therefore captures the compiler's bare
	`print(...)` or `raise ...` in every method of that class and of its
	subclasses: `Sys.print` inside `Printer.print` recursed until
	`SystemStackError`, and a `throw` inside a class with a `raise` method called
	the user's method.

	The bare form stays the default because it is what a Rubyist writes. The
	explicit `Kernel.` receiver is used only when the enclosing class cannot be
	proved free of a same-named member. `RubyCompiler` records the result of
	`shadowedNamesOnUse` once per class and passes the names back; this module
	keeps no state.
**/
class RubyKernelCallLowering {
	static final KERNEL_NAMES = ["puts", "print", "exit", "raise"];
	static inline final REQUIRE_RELATIVE = "require_relative";
	static final RUBY_MIXIN_META = [":rubyInclude", ":rubyPrepend", ":rubyExtend"];

	/**
		`shadowedNames` of `classType`, found on the first call and kept.

		Most classes that Reflaxe visits emit no `Kernel` call, and Rails mode
		drops most of them, but the answer reads every member of the class and
		of its superclasses.

		With `declaredOnly` the answer has only the names that a Haxe
		declaration lists. The lowerings that emitted a bare `raise` in Rails
		classes use it: such a class always has an extern superclass, and its
		output must stay the same when no member is named `raise`.
	**/
	public static function shadowedNamesOnUse(classType:ClassType):(?declaredOnly:Bool) -> Array<String> {
		var names:Null<Array<String>> = null;
		return (?declaredOnly) -> declaredOnly == true ? declaredNames(classType) : names ?? (names = shadowedNames(classType));
	}

	/** The `Kernel` names that `classType` or a superclass declares in Haxe, an extern superclass included. **/
	static function declaredNames(classType:ClassType):Array<String> {
		var declared:Array<String> = [];
		var current:Null<ClassType> = classType;
		while (current != null) {
			for (field in current.fields.get().concat(current.statics.get())) {
				var name = rubyMemberName(field);
				if (name == REQUIRE_RELATIVE || KERNEL_NAMES.contains(name)) {
					declared.push(name);
				}
			}
			current = current.superClass == null ? null : RubyTypeSnapshots.classOf(current.superClass.t);
		}
		return declared;
	}

	/** The `require_relative` line of `path` for the body of `classType`, where an inherited class method can have that name. **/
	public static function requireInClassBody(classType:ClassType, path:String):RubyStatement {
		return declaredNames(classType).contains(REQUIRE_RELATIVE) ? RubyExprStatement(RubyCall(RubyConstantPath("Kernel"), REQUIRE_RELATIVE,
			[RubyString(path)])) : RubyRequireDecl(RubyRequireRelativePath, path);
	}

	/**
		Writes each `{Kernel#name}` of a std `__ruby__` template as `name`, or as
		`Kernel.name` when the class that the inline function is written into
		declares that name. The marker is not valid Ruby, so it cannot be a part
		of a template that an application wrote.
	**/
	public static function template(code:String, declared:() -> Array<String>):String {
		return code.indexOf("{Kernel#") == -1 ? code : ~/{Kernel#(\w+)}/g.map(code,
			marker -> (declared().contains(marker.matched(1)) ? "Kernel." : "") + marker.matched(1));
	}

	/**
		Returns the compiler-emitted `Kernel` names that a bare call inside
		`classType` could resolve to something else.

		A name is shadowed when the class or one of its superclasses declares a
		static or instance member that Ruby sees under that name. Static and
		instance members are not separated: the check stays cheap and an extra
		`Kernel.` receiver is always correct. An extern superclass or a Ruby mixin
		contract brings methods the Haxe declaration may not list, so every name is
		treated as shadowed there.
	**/
	static function shadowedNames(classType:ClassType):Array<String> {
		var shadowed:Array<String> = [];
		var current:Null<ClassType> = classType;
		var first = true;
		while (current != null) {
			if ((!first && current.isExtern) || hasRubyMixin(current)) {
				return KERNEL_NAMES.copy();
			}
			for (field in current.fields.get().concat(current.statics.get())) {
				var name = rubyMemberName(field);
				if (KERNEL_NAMES.indexOf(name) != -1 && shadowed.indexOf(name) == -1) {
					shadowed.push(name);
				}
			}
			first = false;
			current = current.superClass == null ? null : RubyTypeSnapshots.classOf(current.superClass.t);
		}
		return shadowed;
	}

	/** Builds `name(args)`, or `Kernel.name(args)` when `name` is shadowed. **/
	public static function call(name:String, args:Array<RubyExpr>, shadowed:Array<String>):RubyExpr {
		return RubyCall(shadowed.indexOf(name) == -1 ? null : RubyConstantPath("Kernel"), name, args);
	}

	/**
		Builds `Sys.println(value)` from the already stringified `text`.

		Haxe always writes the text and then one newline. Ruby `puts` writes no
		newline of its own when the text already ends in one, so `puts("a\n")`
		prints one line where Haxe prints two.

		`ruby_first` keeps `puts(text)`: the Ruby convention wins there. With
		`exact` (the `portable` profile) `puts` is kept only when `value` is
		proved not to end in a newline; every other value becomes
		`print(text, "\n")`, which is plain Ruby and always adds the newline.
		See docs/profiles.md, "Text Output And Trimming".
	**/
	public static function println(value:TypedExpr, text:RubyExpr, shadowed:Array<String>, exact:Bool):RubyExpr {
		return !exact || endsWithoutNewline(value) ? call("puts", [text], shadowed) : call("print", [text, RubyString("\n")], shadowed);
	}

	/**
		True when the text of `expr` cannot end in a newline: a literal that does
		not, a number or Bool (their text has no newline), `Std.string` of such a
		value, a `+` whose right side is one, or a ternary whose two branches are.
		Parentheses, casts, and a block of one expression (Haxe types a
		parenthesized ternary inside a ternary as one) are looked through.
		Anything else may end in one: `this` and `super` print with their
		`toString`, which can return any text.
	**/
	static function endsWithoutNewline(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TConst(TString(text)): !StringTools.endsWith(text, "\n");
			case TConst(TInt(_) | TFloat(_) | TBool(_) | TNull): true;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null) | TBlock([inner]): endsWithoutNewline(inner);
			case TIf(_, whenTrue, whenFalse) if (whenFalse != null): endsWithoutNewline(whenTrue) && endsWithoutNewline(whenFalse);
			case TBinop(OpAdd, _, right): endsWithoutNewline(right);
			case TCall({expr: TField(_, FStatic(_.toString() => "Std", _.get().name => "string"))}, [inner]): endsWithoutNewline(inner);
			case _: isNumberOrBool(expr.t);
		}
	}

	static function isNumberOrBool(type:haxe.macro.Type):Bool {
		return switch (haxe.macro.TypeTools.follow(type)) {
			case TAbstract(_.toString() => "Null", [inner]): isNumberOrBool(inner);
			case TAbstract(_.toString() => name, []): name == "Int" || name == "Float" || name == "Bool";
			case _: false;
		}
	}

	/** Builds the `raise(ArgumentError, message)` statement of a compiler-owned argument guard. **/
	public static function raiseArgumentError(message:RubyExpr, shadowed:Array<String>):RubyStatement {
		return RubyExprStatement(call("raise", [RubyLocal("ArgumentError"), message], shadowed));
	}

	/**
		Rewrites every structural `raise` below `expr` to `Kernel.raise(...)` when
		the enclosing class shadows `raise`. A bare re-raise becomes
		`Kernel.raise()`, which also re-raises `$!`. Lambdas and blocks keep the
		enclosing `self`, so the rewrite descends into them.

		With a Haxe local named `raise` (`localRaise`), Ruby reads a bare `raise`
		as that local, and the exception of an unmatched `catch` is lost. The
		empty parentheses of `raise()` make it a call again.
	**/
	public static function qualifyRaise(expr:RubyExpr, shadowed:Array<String>, localRaise:Bool):RubyExpr {
		return shadowed.contains("raise") ? mapRaise(expr, RubyConstantPath("Kernel"), true) : localRaise ? mapRaise(expr, null, false) : expr;
	}

	static function mapRaise(expr:RubyExpr, receiver:Null<RubyExpr>, all:Bool):RubyExpr {
		var mapped = RubyASTChildren.mapExprImmediate(expr, child -> mapRaise(child, receiver, all),
			(statement, _) -> mapRaiseStatement(statement, receiver, all));
		return switch (mapped) {
			case RubyRaise(exception) if (all || exception == null): RubyCall(receiver, "raise", exception == null ? [] : [exception]);
			case _: mapped;
		}
	}

	static function mapRaiseStatement(statement:RubyStatement, receiver:Null<RubyExpr>, all:Bool):RubyStatement {
		return RubyASTChildren.mapStatementImmediate(statement, child -> mapRaise(child, receiver, all), (child, _) -> mapRaiseStatement(child, receiver, all));
	}

	static function hasRubyMixin(classType:ClassType):Bool {
		for (name in RUBY_MIXIN_META) {
			if (classType.meta.has(name)) {
				return true;
			}
		}
		return false;
	}

	/** Mirrors `RubyCompiler.rubyFieldName`: a string `@:native` wins over the snake_case name. **/
	static function rubyMemberName(field:ClassField):String {
		for (entry in field.meta.extract(":native")) {
			if (entry.params != null && entry.params.length > 0) {
				switch (entry.params[0].expr) {
					case EConst(CString(value, _)) | EConst(CIdent(value)) if (value.length > 0):
						return value;
					case _:
				}
			}
		}
		return RubyNaming.toMethodName(field.name);
	}
}
#end
