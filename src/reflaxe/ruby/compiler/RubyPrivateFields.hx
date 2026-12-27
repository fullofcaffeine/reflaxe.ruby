package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.ModuleType;
import haxe.macro.Type.VarAccess;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.ast.RubyAST.RubyAttributeKind;
import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyMemberVisibility;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.compiler.RubyPlaceLowering.RubyPlace;

using reflaxe.helpers.ClassFieldHelper;

/**
	Decides the Ruby visibility of what a Haxe class keeps private, and which
	accesses must bypass that visibility.

	Default output declares every instance variable with a public
	`attr_accessor` and every method public, so Ruby callers can read, write
	and call what Haxe keeps private: the `StringBuf` override exposes
	`buffer`. Two opt-in defines change that:

	- `-D reflaxe_ruby_private_field_accessors` (1.x, variables only): the
	  accessor of a private instance variable is `protected attr_accessor`.
	- `-D reflaxe_ruby_private_members` (everything Haxe keeps private): the
	  same for variables, and also `protected :bump` after each private
	  instance method, and the reader or writer of a public variable that Haxe
	  restricts (`(default, null)`, `(default, never)`, `final`, the storage
	  of `(get, set)`) is protected while the other one stays public:
	  `attr_reader :count` and `protected attr_writer :count`. It is a
	  separate define because the first one shipped in a release: extending it
	  would change the output of the programs that already use it.

	Why `protected` and not `private` or a bare `@buffer`: Haxe `private` lets
	the class and its subclasses use the member on any instance of the class,
	as in `other.balance` in a `compare(other)` method. Ruby allows a call of a
	protected method with an explicit receiver when `self` is an instance of
	the class that declared the method, which is the same rule. A private Ruby
	method refuses `other.balance`, and a bare instance variable would need
	`instance_variable_get` for every receiver other than `self`. So the code
	that the compiler already emits inside instance methods (`self.balance`,
	`other.bump(1)`) keeps working unchanged.

	Haxe also allows accesses where `self` is not such an instance: a static
	method of the class (`self` is the class object), a class named by
	`@:access`, `@:allow` or `@:privateAccess`, and an `inline` method expanded
	in another class. The compiler knows which class's instance method it is
	lowering (`within`), and selects those other accesses. They lower to
	`receiver.__send__(:balance)`, `receiver.__send__(:balance=, value)`
	(`RubyPlaceLowering.SendPlace`) and `receiver.__send__(:bump, 1)`
	(`dispatch`). `__send__` and not `send`, because a Haxe class may declare
	its own `send`.

	One case needs the whole program. Ruby checks `self` against the class of
	the method that it finds at run time, so when a subclass overrides a
	private method, the override is a protected method of the subclass: the
	base class calling `other.bump()` on an instance of that subclass is
	refused. Reflaxe passes every compiled type to `useTypes`, and a call on a
	receiver other than `self` lowers to `__send__` when a subclass of the
	receiver's type overrides the method and the calling class does not
	inherit that override.

	Not affected:

	- Static members keep their public visibility. An instance method reaches
	  a private static through the class constant (`Account.serial`), and no
	  Ruby visibility of a singleton method allows that call while refusing
	  others.
	- Rails artifacts (models, controllers, mailers, jobs, channels, cable
	  connections). A model declares no accessor for its attributes, and Rails
	  calls artifact members by name, so `RailsActionVisibility` decides their
	  visibility: the private Haxe methods and variables of the classes that
	  Rails dispatches by name (controllers, mailers, channels) are private
	  Ruby members without a define, and under `MEMBERS_DEFINE` the private
	  variables of jobs and cable connections too. The other classes of a
	  Rails build, such as the compiled std types, follow the defines.
	- Extern classes and interfaces, which the compiler does not declare.
	- Constructors (Ruby `initialize` is private anyway) and `dynamic`
	  methods, which are stored functions.
	- The accessor method of a public property direction: `get_limit` of
	  `public var limit(get, set)` stays public, because Haxe calls it for
	  every read of `limit`, also outside the class.
	- `toString` and `iterator`, which the hxruby runtime calls by name for
	  `Std.string` and `for` loops, and methods with a Ruby keyword or block
	  signature (`@:rubyKwargs`, `@:rubyBlockArg`), which exist for Ruby
	  callers.
	- Reflection: hxruby reads and writes the instance variable directly
	  (`Reflect.field`, `Reflect.setField`, `Dynamic` access), lists a variable
	  by its writer of any visibility (`Reflect.fields`), and finds a protected
	  method (`Reflect.field`, `Reflect.getProperty`, `Dynamic` calls). One
	  answer changes: `Reflect.hasField` on a private variable that was never
	  assigned is false, because a variable is found by its public methods or
	  its value there. Haxe guarantees `hasField` only for anonymous
	  structures.

	This is opt-in for 1.x because Ruby code may call the public members
	today. The default (no define) leaves every declaration and access as is.
**/
class RubyPrivateFields {
	public static inline final DEFINE = "reflaxe_ruby_private_field_accessors";
	public static inline final MEMBERS_DEFINE = "reflaxe_ruby_private_members";

	/** Haxe methods that the hxruby runtime calls by name (`Std.string`, `for` loops), so they stay public. **/
	static final RUNTIME_PROTOCOL_METHODS = ["toString", "iterator"];

	/** Private instance variables get protected accessors (either define). **/
	static var variablesEnabled:Bool = false;

	/** Private methods and restricted accessors are protected too (`MEMBERS_DEFINE`). **/
	static var membersEnabled:Bool = false;

	static var isRailsArtifact:ClassType->Bool = _ -> false;
	static var moduleTypes:Array<ModuleType> = [];

	/** The classes that override a method with a protected one, by `memberKey` of the first declaration; built on first use. **/
	static var protectedOverrides:Null<Map<String, Array<ClassType>>> = null;

	/** The class whose instance method is being lowered; null in a static method, a class body, or a top-level expression. **/
	static var instanceContext:Null<ClassType> = null;

	/**
		Reads the defines; called at the start of each build. `railsArtifact`
		tells which classes the compiler emits as Rails artifacts.
	**/
	public static function reset(railsArtifact:ClassType->Bool):Void {
		membersEnabled = Context.defined(MEMBERS_DEFINE);
		variablesEnabled = membersEnabled || Context.defined(DEFINE);
		isRailsArtifact = railsArtifact;
		instanceContext = null;
		protectedOverrides = null;
	}

	/** Records the module types that Reflaxe compiles in this build; the override check reads them. **/
	public static function useTypes(types:Array<ModuleType>):Void {
		moduleTypes = types;
		protectedOverrides = null;
	}

	/**
		Declares the Ruby accessor of the instance variable `field` of `owner`;
		`name` is its Ruby name. The reader and the writer get separate
		declarations only when one of them is protected and the other is not.
	**/
	public static function declareVariable(owner:ClassType, field:ClassField, name:String):Array<RubyStatement> {
		var reader = visibility(readerProtected(owner, field));
		var writer = visibility(writerProtected(owner, field));
		if (reader == writer) {
			return [RubyAttributeDecl(RubyAttrAccessor, name, reader)];
		}
		return [
			RubyAttributeDecl(RubyAttrReader, name, reader),
			RubyAttributeDecl(RubyAttrWriter, name, writer)
		];
	}

	static function visibility(isProtected:Bool):RubyMemberVisibility {
		return isProtected ? RubyProtectedMember : RubyPublicMember;
	}

	/** Adds the compiled method `field` of `owner` to `body`, followed by `protected :name` when the method is protected. **/
	public static function declareMethod(body:Array<RubyStatement>, owner:ClassType, field:ClassFuncData, method:RubyStatement):Void {
		body.push(method);
		switch (method) {
			case RubyMethodDecl(name, _, _) if (!field.isStatic
				&& !RubyMethodFields.isHaxeConstructor(field)
				&& isProtectedMethod(owner, field.field)):
				body.push(RubyVisibilityDecl(RubyProtectedMember, name));
			case _:
		}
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

	/** The class whose instance method is being lowered, or null when `self` is no instance. **/
	public static inline function currentInstance():Null<ClassType> {
		return instanceContext;
	}

	/**
		The place of the instance variable that `access` reaches on `receiver`
		(already lowered), whose Ruby name is `name`: `receiver.name`, or a
		`SendPlace` where Ruby would refuse that for a read or, when `write`
		is true, for an assignment.
	**/
	public static function place(access:FieldAccess, receiver:RubyExpr, name:String, write:Bool):RubyPlace {
		return (write ? writeNeedsSend(access) : readNeedsSend(access)) ? SendPlace(receiver, name) : NativePlace(RubyReferenceLowering.member(receiver, name));
	}

	/** True when reading the instance variable of `access` here needs `__send__`. **/
	static function readNeedsSend(access:FieldAccess):Bool {
		return switch (access) {
			case FInstance(classRef, _, fieldRef) if (variablesEnabled): var field = fieldRef.get(); var owner = declaringClass(RubyTypeSnapshots.classOf(classRef),
					field.name); readerProtected(owner, field) && !insideClassOf(owner);
			case _: false;
		}
	}

	/**
		True when an assignment to the instance variable of `access` here needs
		`__send__`. The place is written, and also read by `+=` and `++`, so
		either protected accessor selects it.
	**/
	static function writeNeedsSend(access:FieldAccess):Bool {
		return switch (access) {
			case FInstance(classRef, _, fieldRef) if (variablesEnabled): var field = fieldRef.get(); var owner = declaringClass(RubyTypeSnapshots.classOf(classRef),
					field.name); (readerProtected(owner, field)
					|| writerProtected(owner, field)) && !insideClassOf(owner);
			case _: false;
		}
	}

	/**
		Returns `call`, the lowered call of the instance method of `access`, or
		the same call through `receiver.__send__(:name, ...)` when Ruby would
		refuse it here. `call` is a `RubyCall` or a `RubyCallableCall`.
	**/
	public static function dispatch(access:FieldAccess, call:RubyExpr):RubyExpr {
		if (!membersEnabled) {
			return call;
		}
		return switch (call) {
			case RubyCall(receiver, name, args) if (receiver != null && callNeedsSend(receiver, access)):
				RubyCall(receiver, "__send__", [RubySymbol(name)].concat(args));
			case RubyCallableCall(receiver, name, args, block) if (receiver != null && callNeedsSend(receiver, access)):
				var symbol:Array<RubyCallArgument> = [RubyPositionalArgument(RubySymbol(name))];
				RubyCallableCall(receiver, "__send__", symbol.concat(args), block);
			case _:
				call;
		}
	}

	/** True when the instance variable `field` of `owner` is private and gets protected accessors. **/
	static function isProtected(owner:ClassType, field:ClassField):Bool {
		return variablesEnabled && !field.isPublic && field.kind.match(FVar(_, _)) && declaresMembers(owner);
	}

	static function readerProtected(owner:ClassType, field:ClassField):Bool {
		return isProtected(owner, field) || restricted(owner, field, true);
	}

	static function writerProtected(owner:ClassType, field:ClassField):Bool {
		return isProtected(owner, field) || restricted(owner, field, false);
	}

	/**
		True when Haxe lets only the class and its subclasses read (`read`) or
		write the public variable `field`: the access is `null`, `never`, or
		`ctor` (the writer of a `final` variable), or the variable is the
		storage behind a `get` or `set` accessor, which only the accessor
		methods read and write directly.
	**/
	static function restricted(owner:ClassType, field:ClassField, read:Bool):Bool {
		if (!membersEnabled || !declaresMembers(owner)) {
			return false;
		}
		return switch (field.kind) {
			case FVar(readAccess, writeAccess): isClassOnly(read ? readAccess : writeAccess);
			case _: false;
		}
	}

	static function isClassOnly(access:VarAccess):Bool {
		return access.match(AccNo | AccNever | AccCall | AccCtor);
	}

	/** True when the instance method `field` of `owner` is declared protected (see the exceptions in the class comment). **/
	static function isProtectedMethod(owner:ClassType, field:ClassField):Bool {
		if (!membersEnabled || field.isPublic || !declaresMembers(owner) || !field.kind.match(FMethod(MethNormal | MethInline))) {
			return false;
		}
		var name = field.getHaxeName();
		return !RUNTIME_PROTOCOL_METHODS.contains(name) && !isPublicAccessor(owner, name) && !hasRubyCallableShape(owner, field.name);
	}

	static function declaresMembers(owner:ClassType):Bool {
		return !owner.isExtern && !owner.isInterface && !isRailsArtifact(owner);
	}

	/** True when `name` is `get_x` or `set_x` of a public property `x` whose read or write calls that accessor. **/
	static function isPublicAccessor(owner:ClassType, name:String):Bool {
		var getter = StringTools.startsWith(name, "get_");
		if (!getter && !StringTools.startsWith(name, "set_")) {
			return false;
		}
		var property = instanceField(owner, name.substr(4));
		if (property == null || !property.isPublic) {
			return false;
		}
		return switch (property.kind) {
			case FVar(read, write): (getter ? read : write).match(AccCall);
			case _: false;
		}
	}

	/** A keyword or block signature can come from the first declaration of an overridden method. **/
	static function hasRubyCallableShape(owner:ClassType, name:String):Bool {
		var current = owner;
		while (current != null) {
			var field = ownField(current, name);
			if (field != null && RubyCallableShape.hasCallableMetadata(field)) {
				return true;
			}
			current = superClassOf(current);
		}
		return false;
	}

	/**
		`receiver` is the lowered receiver. `this` and the closure alias of
		`this` both lower to `self`, and a call on `self` always passes Ruby's
		check: `self` is an instance of the class of every method it finds.
	**/
	static function callNeedsSend(receiver:RubyExpr, access:FieldAccess):Bool {
		var receiverClass:ClassType;
		var field:ClassField;
		switch (access) {
			case FInstance(classRef, _, fieldRef):
				receiverClass = RubyTypeSnapshots.classOf(classRef);
				field = fieldRef.get();
			case _:
				return false;
		}
		var owner = declaringClass(receiverClass, field.name);
		if (!isProtectedMethod(owner, field)) {
			return false;
		}
		if (!insideClassOf(owner)) {
			return true;
		}
		return !receiver.match(RubyLocal("self")) && overriddenOutside(receiverClass, owner, field.name);
	}

	/**
		True when a subclass of `receiverClass` overrides the method `name` with
		a protected method that the current class does not inherit. The receiver
		may be an instance of that subclass, and Ruby would then check `self`
		against the subclass.
	**/
	static function overriddenOutside(receiverClass:ClassType, owner:ClassType, name:String):Bool {
		var receiverKey = typeKey(receiverClass);
		for (subclass in protectedOverridesOf(originClass(owner, name), name)) {
			if (typeKey(subclass) != receiverKey && extendsOrIs(subclass, receiverClass) && !extendsOrIs(instanceContext, subclass)) {
				return true;
			}
		}
		return false;
	}

	static function protectedOverridesOf(origin:ClassType, name:String):Array<ClassType> {
		if (protectedOverrides == null) {
			var found:Map<String, Array<ClassType>> = [];
			for (moduleType in moduleTypes) {
				switch (moduleType) {
					case TClassDecl(classRef):
						var classType = RubyTypeSnapshots.classOf(classRef);
						for (fieldRef in classType.overrides) {
							var field = fieldRef.get();
							if (isProtectedMethod(classType, field)) {
								var key = memberKey(originClass(classType, field.name), field.name);
								if (!found.exists(key)) {
									found.set(key, []);
								}
								found.get(key).push(classType);
							}
						}
					case _:
				}
			}
			protectedOverrides = found;
		}
		return protectedOverrides.get(memberKey(origin, name)) ?? [];
	}

	static function insideClassOf(owner:ClassType):Bool {
		return instanceContext != null && extendsOrIs(instanceContext, owner);
	}

	/** The class in the superclass chain of `start` that declares the instance field `name`; Ruby checks `self` against it. **/
	static function declaringClass(start:ClassType, name:String):ClassType {
		var current = start;
		while (current != null) {
			if (ownField(current, name) != null) {
				return current;
			}
			current = superClassOf(current);
		}
		return start;
	}

	/** The highest class in the superclass chain of `start` that declares `name`: the first declaration of an overridden method. **/
	static function originClass(start:ClassType, name:String):ClassType {
		var origin = start;
		var current = superClassOf(start);
		while (current != null) {
			if (ownField(current, name) != null) {
				origin = current;
			}
			current = superClassOf(current);
		}
		return origin;
	}

	static function instanceField(start:ClassType, name:String):Null<ClassField> {
		var current = start;
		while (current != null) {
			var field = ownField(current, name);
			if (field != null) {
				return field;
			}
			current = superClassOf(current);
		}
		return null;
	}

	static function ownField(type:ClassType, name:String):Null<ClassField> {
		for (field in type.fields.get()) {
			if (field.name == name) {
				return field;
			}
		}
		return null;
	}

	static function superClassOf(type:ClassType):Null<ClassType> {
		return type.superClass == null ? null : RubyTypeSnapshots.classOf(type.superClass.t);
	}

	static function extendsOrIs(candidate:ClassType, ancestor:ClassType):Bool {
		var key = typeKey(ancestor);
		var current = candidate;
		while (current != null) {
			if (typeKey(current) == key) {
				return true;
			}
			current = superClassOf(current);
		}
		return false;
	}

	static function memberKey(type:ClassType, name:String):String {
		return typeKey(type) + "#" + name;
	}

	static function typeKey(type:ClassType):String {
		return type.pack.concat([type.name]).join(".");
	}
}
#end
