package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.ruby.naming.RubyMemberNames;
import reflaxe.ruby.rails.RailsRuntimeConstants;
import reflaxe.ruby.rails.RailsStdSupport;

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

	/** A superclass or a Ruby mixin must exist when Ruby loads the declaration. **/
	ParentClass;

	Mixin;

	/** The type argument of `Std.isOfType` or `Std.is`. **/
	TypeCheck;

	/** The type of a checked cast, `cast(value, Marker)`. **/
	CheckedCast;

	/** The type of a `catch` clause. **/
	CatchType;
}

/** The reason the declaration cannot supply a Ruby constant determines the suggested fix. **/
private enum ErasedDeclaration {
	MarkedClass;
	MarkedEnumOrAbstract;
	SysFacade;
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
	- `new`, an enum constructor, a superclass or an explicit mixin;
	- the type of `Std.isOfType`, of a checked cast, and of a `catch` clause.

	Such a use of a compile-time-only type is a compile error in every mode,
	because the generated Ruby would raise `NameError` or, for a checked cast,
	skip the check that Haxe makes. An extern normally names an existing Ruby constant.
	An explicitly erased extern can instead carry compiler substitutions, so
	it needs a native name for any surviving reference. A call that the compiler lowers specially (`Reflect`,
	a `@:rubyExtensionExpr` carrier, a macro) writes no constant and never
	reaches these checks. The body of a type that the compiler does not emit is
	never lowered, so a compile sentinel that is itself `@:rubyNoEmit` (the
	todoapp `Main`) may name compile-time-only types.

	A stateless sys facade also has no class constant. Its methods inline at
	direct calls and a module holds only the callbacks that code uses.

	In Rails mode the same uses of a class that compiles to a Rails artifact
	without a constant (a view, routes, a migration, a test) are reported by
	`RailsRuntimeConstants`, as a warning in major 1.
**/
class RubyErasedTypeUses {
	static var railsMode:Bool = false;

	/** Starts a build with the module types that Reflaxe compiles. **/
	public static function reset(moduleTypes:Array<ModuleType>, isRailsMode:Bool):Void {
		railsMode = isRailsMode;
		RubyRuntimeReferences.reset(moduleTypes);
		RailsRuntimeConstants.reset();
	}

	/** Check the declaration only where lowering actually needs its constant. */
	public static function require(moduleType:ModuleType, use:RubyTypeUse, pos:Position):Void {
		switch (moduleType) {
			case TClassDecl(ref):
				requireClass(RubyTypeSnapshots.classOf(ref), use, pos);
			case TEnumDecl(ref):
				var type = RubyTypeSnapshots.enumOf(ref);
				if (isCompileTimeOnly(type))
					Context.error(message(type, use, MarkedEnumOrAbstract), pos);
			case TAbstract(ref):
				// An abstract value can arrive as its implementation class.
				// Only a reference to the abstract itself needs the shell module.
				var type = ref.get();
				if (isCompileTimeOnly(type))
					Context.error(message(type, use, MarkedEnumOrAbstract), pos);
				if (railsMode && RubyMemberNames.nativeNameOf(type.meta) == null && !RailsStdSupport.isStdRubyType(type.pack, type.name)) {
					Context.error('Rails mode does not emit a Ruby constant for abstract ${type.name}. Use a type with a Ruby constant.', pos);
				}
			case _:
		}
	}

	/** Static references and constructors already have the class snapshot. */
	public static function requireClass(type:ClassType, use:RubyTypeUse, pos:Position):Void {
		// Rails route DSLs may use self as a receiver. It is not a class
		// constant and cannot stand in for one in a runtime type test.
		if ((isTypeTest(use) || use.match(Construction | ParentClass)) && RubyMemberNames.nativeNameOf(type.meta) == "self") {
			Context.error('@:native("self") names a receiver. Use a Ruby class constant here.', pos);
		}
		if (isCompileTimeOnly(type)) {
			Context.error(message(type, use, MarkedClass), pos);
		} else if (RubyErasedTypes.isSysFacade(type)) {
			Context.error(message(type, use, SysFacade), pos);
		} else if (railsMode) {
			RailsRuntimeConstants.requireClassConstant(type, pos, use);
		}
	}

	/** Check only emitted subclasses. Framework marker interfaces are erased separately. **/
	public static function requireParent(owner:ClassType):Void {
		if (owner.superClass != null) {
			var parent = RubyTypeSnapshots.classOf(owner.superClass.t);
			requireClass(parent, ParentClass, owner.pos);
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
			case TAbstract(abstractRef, _):
				require(TAbstract(abstractRef), CatchType, pos);
			case _:
		}
	}

	/** True when the type is `@:rubyNoEmit` and no Ruby code defines its constant. **/
	public static function isCompileTimeOnly(type:BaseType):Bool {
		return (type.meta.has(":rubyNoEmit") || type.meta.has(":railsNoEmit")) && RubyMemberNames.nativeNameOf(type.meta) == null;
	}

	/** A named Ruby mixin can be supplied by a gem. Otherwise the Haxe declaration owns it. **/
	public static function mixin(type:ClassType, pos:Position, path:String):String {
		requireClass(type, Mixin, pos);
		return path;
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

	static function message(type:BaseType, use:RubyTypeUse, declaration:ErasedDeclaration):String {
		// Private declarations carry a compiler-added _Module package.
		var name = [for (part in type.pack) if (!StringTools.startsWith(part, "_")) part].concat([type.name]).join(".");
		var lead = switch (use) {
			case TypeValue: "cannot be used as a runtime value or as the owner of a static member";
			case StaticMember: "cannot be the owner of a static field or method value at runtime";
			case Construction: "cannot be constructed at runtime";
			case ParentClass: "cannot be a Ruby superclass";
			case Mixin: "cannot be a Ruby mixin";
			case EnumConstructor: "cannot supply an enum constructor at runtime";
			case TypeCheck | CheckedCast | CatchType: "cannot be " + typeTestPhrase(use);
		}
		var fix = switch (use) {
			case CatchType: "Catch a type that has a Ruby constant.";
			case CheckedCast | TypeCheck: "Check for a type that has a Ruby constant.";
			case TypeValue if (declaration == SysFacade): "Use a method directly or pass it as a function.";
			case _ if (declaration == SysFacade): "Use a type that has a Ruby constant.";
			case TypeValue if (declaration == MarkedClass): 'For a type reference, use a typed null local (var ref:Class<$name> = null). For a call, use an inline function or a macro.';
			case _: "Use a type that the compiler emits or remove its erasure metadata.";
		}
		if (declaration == SysFacade)
			return '$name $lead. The compiler inlines direct calls and emits no Ruby class. $fix';
		var marker = type.meta.has(":rubyNoEmit") ? "@:rubyNoEmit" : "@:railsNoEmit";
		return '$name $lead. $marker makes it compile-time-only, so it has no Ruby constant. $fix';
	}
}
#end
