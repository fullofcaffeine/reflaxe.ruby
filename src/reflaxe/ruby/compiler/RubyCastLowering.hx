package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;

/**
	Owns Haxe's checked cast, `cast(value, Type)`.

	Haxe gives the value back when it is null or of the type, and throws the
	String `Class cast error` otherwise. Ruby has no cast, so the check is the
	runtime call `HXRuby.checked_cast(value, Type)`, which uses the same type
	test as `Std.isOfType`.

	The call is left out when it cannot fail or cannot run: the static type of
	the value already is the class or one of its subclasses, or the type is
	compile-time-only (`@:rubyNoEmit`) and so has no Ruby constant. The unchecked
	form `cast value` never reaches this service.
**/
class RubyCastLowering {
	/**
		Lowers `cast(inner, target)`.

		`value` is the lowered `inner`. `typeReference` builds the Ruby constant
		of `target`, and `raisingRuntime` builds the hxruby call and records that
		the helper raises a Haxe value.
	**/
	public static function checked(inner:TypedExpr, target:ModuleType, value:RubyExpr, typeReference:Void->RubyExpr,
			raisingRuntime:(RubyRuntimeHelper, Array<RubyExpr>) -> RubyExpr):RubyExpr {
		if (hasNoRubyConstant(target) || alwaysSucceeds(inner.t, target)) {
			return value;
		}
		return raisingRuntime(RubyRuntimeHelper.CheckedCast, [value, typeReference()]);
	}

	static function hasNoRubyConstant(target:ModuleType):Bool {
		var meta = switch (target) {
			case TClassDecl(classRef): classRef.get().meta;
			case TEnumDecl(enumRef): enumRef.get().meta;
			case TTypeDecl(typeRef): typeRef.get().meta;
			case TAbstract(abstractRef): abstractRef.get().meta;
		}
		return meta.has(":rubyNoEmit") || meta.has(":railsNoEmit");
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
