package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.ruby.naming.RubyMemberNames;
import reflaxe.ruby.rails.RailsRuntimeConstants;

/** Distinguish how lowered code would refer to a missing Ruby constant. **/
enum RubyTypeUse {
	/** The type as a value: `var c = Marker`, an argument of `Type` or `Std.downcast`, or the owner of a static call or write. **/
	TypeValue;

	/** A static variable read or a static method value: `Marker.count`, `var f = Marker.label`. **/
	StaticMember;

	/** `new Marker()`. **/
	Construction;

	/** An enum constructor: `Token.Open`. **/
	EnumConstructor;

	/** The type argument of `Std.isOfType` or `Std.is`. **/
	TypeCheck;

	/** The type of a checked cast, `cast(value, Marker)`. **/
	CheckedCast;

	/** The type of a `catch` clause. **/
	CatchType;
}

/**
	Rejects runtime code that names a type with no Ruby constant.

	`@:rubyNoEmit` (and its older alias `@:railsNoEmit`) makes a type
	compile-time-only: the compiler writes no Ruby class, module, or enum for
	it. Type annotations, unchecked casts (`cast value`), inline functions, and
	macros may still use it, because none of them reaches the generated Ruby.
	Each lowering that would write the Ruby constant of a type asks this class
	first:

	- the type as a value, which includes the owner of a static call or write;
	- a static variable read or a static method value;
	- `new` and an enum constructor;
	- the type of `Std.isOfType`, of a checked cast, and of a `catch` clause.

	Such a use of a compile-time-only type is a compile error in every mode,
	because the generated Ruby would raise `NameError` or, for a checked cast,
	skip the check that Haxe makes. An extern type and a type
	with `@:native` name a constant that Ruby code defines, so they are not
	compile-time-only. A call that the compiler lowers specially (`Reflect`,
	a `@:rubyExtensionExpr` carrier, a macro) writes no constant and never
	reaches these checks. The body of a type that the compiler does not emit is
	never lowered, so a compile sentinel that is itself `@:rubyNoEmit` (the
	todoapp `Main`) may name compile-time-only types.

	In Rails mode the same uses of a class that compiles to a Rails artifact
	without a constant (a view, routes, a migration, a test) are reported by
	`RailsRuntimeConstants`, as a warning in major 1.
**/
class RubyErasedTypeUses {
	static var railsMode:Bool = false;

	/** Starts a build with the module types that Reflaxe compiles. **/
	public static function reset(moduleTypes:Array<ModuleType>, isRailsMode:Bool):Void {
		railsMode = isRailsMode;
		RailsRuntimeConstants.reset(moduleTypes);
	}

	/** Check the declaration only where lowering actually needs its constant. */
	public static function require(moduleType:ModuleType, use:RubyTypeUse, pos:Position):Void {
		switch (moduleType) {
			case TClassDecl(ref):
				requireClass(RubyTypeSnapshots.classOf(ref), use, pos);
			case TEnumDecl(ref):
				var type = RubyTypeSnapshots.enumOf(ref);
				if (isCompileTimeOnly(type)) Context.error(message(type, use, false), pos);
			case _:
		}
	}

	/** Static references and constructors already have the class snapshot. */
	public static function requireClass(type:ClassType, use:RubyTypeUse, pos:Position):Void {
		if (isCompileTimeOnly(type)) {
			Context.error(message(type, use, true), pos);
		} else if (railsMode) {
			RailsRuntimeConstants.requireClassConstant(type, pos, use);
		}
	}

	/** A lowered token or a special call never asks for the owner's path. */
	public static function staticOwner(type:ClassType, path:String, pos:Position):String {
		requireClass(type, StaticMember, pos);
		return path;
	}

	/** `require` for the type of a `catch` clause. **/
	public static function requireCaught(type:Type, pos:Position):Void {
		switch (TypeTools.follow(type)) {
			case TInst(classRef, _):
				require(TClassDecl(classRef), CatchType, pos);
			case TEnum(enumRef, _):
				require(TEnumDecl(enumRef), CatchType, pos);
			case _:
		}
	}

	/** True when the type is `@:rubyNoEmit` and no Ruby code defines its constant. **/
	static function isCompileTimeOnly(type:BaseType):Bool {
		return !type.isExtern
			&& (type.meta.has(":rubyNoEmit") || type.meta.has(":railsNoEmit"))
			&& RubyMemberNames.nativeNameOf(type.meta) == null;
	}

	/** True for a use that tests the runtime type of a value. **/
	public static function isTypeTest(use:RubyTypeUse):Bool {
		return switch (use) {
			case TypeCheck | CheckedCast | CatchType: true;
			case _: false;
		}
	}

	/** The subject of a sentence about a type test, for `use`. **/
	public static function typeTestPhrase(use:RubyTypeUse):String {
		return switch (use) {
			case CheckedCast: "the type of a checked cast";
			case CatchType: "the type of a catch clause";
			case _: "the type of a runtime type check (Std.isOfType)";
		}
	}

	static function message(type:BaseType, use:RubyTypeUse, isClass:Bool):String {
		// Private declarations carry a compiler-added _Module package.
		var name = [for (part in type.pack) if (!StringTools.startsWith(part, "_")) part].concat([type.name]).join(".");
		var lead = switch (use) {
			case TypeValue: "cannot be used as a runtime value or as the owner of a static member";
			case StaticMember: "cannot be the owner of a static field or method value at runtime";
			case Construction: "cannot be constructed at runtime";
			case EnumConstructor: "cannot supply an enum constructor at runtime";
			case TypeCheck | CheckedCast | CatchType: "cannot be " + typeTestPhrase(use);
		}
		var fix = switch (use) {
			case CatchType: "Catch a type that has a Ruby constant.";
			case CheckedCast | TypeCheck: "Check for a type that has a Ruby constant.";
			case TypeValue if (isClass): 'For a type reference, use a typed null local (var ref:Class<$name> = null). For a call, use an inline function or a macro.';
			case _: "Use a type that the compiler emits or remove its erasure metadata.";
		}
		var marker = type.meta.has(":rubyNoEmit") ? "@:rubyNoEmit" : "@:railsNoEmit";
		return '$name $lead. $marker makes it compile-time-only, so it has no Ruby constant. $fix';
	}
}
#end
