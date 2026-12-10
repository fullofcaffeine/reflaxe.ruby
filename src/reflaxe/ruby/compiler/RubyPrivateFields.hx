package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.FieldAccess;

/**
	Decides the Ruby visibility of the accessor of a private Haxe instance
	variable, and which accesses must bypass it.

	Default output declares every instance variable with a public
	`attr_accessor`, so Ruby callers can read and write state that Haxe keeps
	private: the `StringBuf` override exposes `buffer`. With
	`-D reflaxe_ruby_private_field_accessors` the accessor of a private
	variable is `protected attr_accessor :buffer`.

	Why `protected` and not `private` or a bare `@buffer`: Haxe `private` lets
	the class and its subclasses use the field on any instance of the class,
	as in `other.balance` in a `compare(other)` method. Ruby allows a call of a
	protected method with an explicit receiver when `self` is an instance of
	the class that declared the method, which is the same rule. A private Ruby
	method refuses `other.balance`, and a bare instance variable would need
	`instance_variable_get` for every receiver other than `self`. So the code
	that the compiler already emits inside instance methods (`self.balance`,
	`other.balance`) keeps working unchanged.

	Haxe also allows accesses where `self` is not such an instance: a static
	method of the class (`self` is the class object), a class named by
	`@:access`, `@:allow` or `@:privateAccess`, and an `inline` method expanded
	in another class. The compiler knows which class's instance method it is
	lowering (`within`), and `needsSend` selects those other accesses. They
	lower to `receiver.__send__(:balance)` and
	`receiver.__send__(:balance=, value)` (`RubyPlaceLowering.SendPlace`).
	`__send__` and not `send`, because a Haxe class may declare its own `send`.

	Not affected:

	- Static variables keep their public accessor. An instance method reads a
	  private static through the class constant (`Account.serial`), and no Ruby
	  visibility of a singleton method allows that call while refusing others.
	- Rails artifacts (models, controllers, mailers, jobs, channels, cable
	  connections). A model declares no accessor for its attributes, and Rails
	  calls artifact members by name. The other classes of a Rails build, such
	  as the compiled std types, follow the define.
	- Extern classes, which the compiler does not declare.
	- Methods: a private method, or the getter and setter of a private
	  property, stays a public Ruby method.
	- Reflection: hxruby reads and writes the instance variable directly
	  (`Reflect.field`, `Reflect.setField`, `Dynamic` access) and lists a
	  variable by its writer of any visibility (`Reflect.fields`). One answer
	  changes: `Reflect.hasField` on a private variable that was never assigned
	  is false, because the runtime checks only public methods there. Haxe
	  guarantees `hasField` only for anonymous structures.

	This is opt-in for 1.x because Ruby code may call the public accessors
	today. The default (no define) leaves every declaration and access as is.
**/
class RubyPrivateFields {
	public static inline final DEFINE = "reflaxe_ruby_private_field_accessors";

	static var enabled:Bool = false;
	static var isRailsArtifact:ClassType->Bool = _ -> false;

	/** The class whose instance method is being lowered; null in a static method, a class body, or a top-level expression. **/
	static var instanceContext:Null<ClassType> = null;

	/**
		Reads the define; called at the start of each build. `railsArtifact`
		tells which classes the compiler emits as Rails artifacts.
	**/
	public static function reset(railsArtifact:ClassType->Bool):Void {
		enabled = Context.defined(DEFINE);
		isRailsArtifact = railsArtifact;
		instanceContext = null;
	}

	/** True when the instance variable `field` of `owner` is declared with a protected accessor. **/
	public static function isProtected(owner:ClassType, field:ClassField):Bool {
		return enabled && !field.isPublic && field.kind.match(FVar(_, _)) && !owner.isExtern && !owner.isInterface && !isRailsArtifact(owner);
	}

	/**
		Runs `body` with the instance context of a method. `owner` is the class
		of an instance method or constructor, and null for a static method,
		where `self` is the class object.
	**/
	public static function within<T>(owner:Null<ClassType>, body:() -> T):T {
		var outer = instanceContext;
		instanceContext = owner;
		// Context.error aborts the build and `reset` clears the context, so
		// restoring it after a successful body is enough.
		var result = body();
		instanceContext = outer;
		return result;
	}

	/**
		True when `access` reads or writes a protected accessor where Ruby
		would refuse the call: outside an instance method of the declaring
		class or one of its subclasses.
	**/
	public static function needsSend(access:FieldAccess):Bool {
		if (!enabled) {
			return false;
		}
		return switch (access) {
			case FInstance(classRef, _, fieldRef): refusedByRuby(classRef.get(), fieldRef.get());
			case _: false;
		}
	}

	static function refusedByRuby(receiverClass:ClassType, field:ClassField):Bool {
		var owner = declaringClass(receiverClass, field.name);
		return isProtected(owner, field) && !(instanceContext != null && extendsOrIs(instanceContext, owner));
	}

	/** The class in the superclass chain of `start` that declares the instance field `name`; Ruby checks `self` against it. **/
	static function declaringClass(start:ClassType, name:String):ClassType {
		var current = start;
		while (current != null) {
			for (field in current.fields.get()) {
				if (field.name == name) {
					return current;
				}
			}
			current = current.superClass == null ? null : current.superClass.t.get();
		}
		return start;
	}

	static function extendsOrIs(candidate:ClassType, ancestor:ClassType):Bool {
		var key = typeKey(ancestor);
		var current = candidate;
		while (current != null) {
			if (typeKey(current) == key) {
				return true;
			}
			current = current.superClass == null ? null : current.superClass.t.get();
		}
		return false;
	}

	static function typeKey(type:ClassType):String {
		return type.pack.concat([type.name]).join(".");
	}
}
#end
