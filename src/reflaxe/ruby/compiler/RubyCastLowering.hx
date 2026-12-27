package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;
import reflaxe.ruby.compiler.RubyErasedTypeUses;

/**
	Owns Haxe's checked cast, `cast(value, Type)`.

	Haxe gives the value back when it is null or of the type, and throws the
	String `Class cast error` otherwise. Ruby has no cast, so the check is the
	runtime call `HXRuby.checked_cast(value, Type)`, which uses the same type
	test as `Std.isOfType`.

	The call is left out when it cannot fail: the static type of the value
	already is the class or one of its subclasses. A cast to a compile-time-only
	type (`@:rubyNoEmit`), which has no Ruby constant to test against, is a
	compile error. A Rails artifact gets a warning in major 1. The unchecked
	form `cast value` never reaches this service.
**/
class RubyCastLowering {
	/**
		Lowers `cast(inner, target)`.

		`value` is the lowered `inner`. `typeReference` builds the Ruby constant
		of `target`, and `raisingRuntime` builds the hxruby call and records that
		the helper raises a Haxe value. `pos` is the position of the cast.
	**/
	public static function checked(inner:TypedExpr, target:ModuleType, value:RubyExpr, typeReference:Void->RubyExpr,
			raisingRuntime:(RubyRuntimeHelper, Array<RubyExpr>) -> RubyExpr, pos:Position):RubyExpr {
		if (alwaysSucceeds(inner.t, target)) {
			return value;
		}
		RubyErasedTypeUses.require(target, CheckedCast, pos);
		// Preserve the existing erasure of abstract casts. Native classes still need the runtime check.
		if (isErasedAbstract(target)) {
			return value;
		}
		return raisingRuntime(RubyRuntimeHelper.CheckedCast, [value, typeReference()]);
	}

	static function isErasedAbstract(target:ModuleType):Bool {
		return switch (target) {
			case TAbstract(ref): var meta = ref.get().meta; meta.has(":rubyNoEmit") || meta.has(":railsNoEmit");
			case _: false;
		}
	}

	/** True when the value's static class is `target` or inherits from it. **/
	static function alwaysSucceeds(valueType:Type, target:ModuleType):Bool {
		return switch [Context.follow(valueType), target] {
			case [TInst(valueRef, _), TClassDecl(targetRef)]: inherits(valueRef.get(), targetRef.get());
			case [TEnum(valueRef, _), TEnumDecl(targetRef)]: isSameType(valueRef.get(), targetRef.get());
			case _: false;
		}
	}

	static function inherits(classType:ClassType, target:ClassType):Bool {
		if (isSameType(classType, target)) {
			return true;
		}
		// A generic constraint proves the same upcast as a concrete superclass.
		switch (classType.kind) {
			case KTypeParameter(constraints):
				for (constraint in constraints) {
					switch (Context.follow(constraint)) {
						case TInst(ref, _) if (inherits(RubyTypeSnapshots.classOf(ref), target)): return true;
						case _:
					}
				}
			case _:
		}
		for (implemented in classType.interfaces) {
			if (inherits(implemented.t.get(), target)) {
				return true;
			}
		}
		return classType.superClass != null && inherits(classType.superClass.t.get(), target);
	}

	static function isSameType(left:BaseType, right:BaseType):Bool {
		return left.module == right.module && left.name == right.name;
	}
}
#end
