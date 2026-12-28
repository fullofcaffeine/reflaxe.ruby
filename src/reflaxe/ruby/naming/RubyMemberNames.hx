package reflaxe.ruby.naming;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.MetadataEntry;
import haxe.macro.Expr.Position;
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.FieldAccess;
import reflaxe.macros.TypeNames;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyHashField;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.compiler.RubyTypeSnapshots;

private typedef MemberNameError = {
	var message:String;
	var pos:Position;
}

/** One class's Haxe-name to Ruby-name tables, plus the collisions found. **/
private typedef ClassMemberNames = {
	/** Instance members this class declares or inherits from a compiled class. **/
	var instance:Map<String, String>;

	/** Static members this class declares. **/
	var statics:Map<String, String>;

	/** Members whose Ruby name is not what the runtime name conversion computes. **/
	var reflectedInstance:Map<String, String>;

	var reflectedStatics:Map<String, String>;

	/**
		Ruby name -> Haxe name of each instance property that has accessors and
		no storage, declared here or inherited. Such a property has no Ruby
		member, but Haxe code and `Reflect` know its name.
	**/
	var instanceProperties:Map<String, String>;

	var errors:Array<MemberNameError>;
}

/** A member of a compiled module that `@:rubyExtend` makes the class method `new` of a class. **/
private typedef ExtendedNew = {
	/** The module that the `@:rubyExtend` entry names. **/
	var extended:ClassType;

	/** The module that declares `field`: `extended`, or a module it includes. **/
	var module:ClassType;

	var field:ClassField;

	/** The `@:rubyExtend` entry on the class. **/
	var pos:Position;
}

private typedef MemberCandidate = {
	var haxeName:String;
	var base:String;
	var pos:Position;
}

/**
	Allocates the Ruby method name of every member of a compiled Haxe class.

	Why: `RubyNaming.toMethodName` looks at one Haxe name at a time. Two Haxe
	members can get one Ruby name (`fooBar` and `foo_bar`, `_x` and `x`, `getX`
	and the accessor `get_x`), and Ruby then keeps only the last definition. A
	member can also take the name of a method that Ruby or the hxruby runtime
	calls on every object (`initialize`, `hash`, `send`, `method`), which breaks
	construction, Hash keys, reflection, and method values.

	What: one table for each class, built from the whole class, in this order:

	1. `@:native("name")` is used as written. It is the documented way out of
	   every rule below, with one limit: a static member cannot take the Ruby
	   name `new` on a class that has a constructor, or as a static method of
	   a `@:rubyConcern`, and neither can an instance member of a module that
	   `@:rubyExtend` adds to such a class (see `validate`).
	2. A member that implements an interface member, or overrides a member of
	   an extern (Ruby) parent, takes the name the interface or the parent uses,
	   so a call through that type reaches it.
	3. A name in the reserved list gets a trailing underscore (`hash` becomes
	   `hash_`). Ruby keywords already use this rule (`end` becomes `end_`).
	4. When two members still share a Ruby name, each one takes its Haxe
	   spelling with the leading and trailing underscores kept (`_x` and `x`,
	   `__fmt` and `fmt`), then rule 3 again. Haxe std depends on this:
	   `DateTools.format` calls `DateTools.__format`.
	5. If rule 4 cannot separate them (`fooBar` and `foo_bar`), compilation
	   stops with an error that names both members and the Ruby name.

	A property that has accessors and no storage (`var v(get, set)`) has no
	Ruby member, but it holds its Ruby name as in rule 4: a member that would
	get that name (the backing field `_v`) takes its Haxe spelling. If `_v`
	were the Ruby `v`, `Reflect.field(o, "v")` would read the backing field
	and Ruby callers would take `o.v` for the property.

	A member without a collision or a reserved name keeps the name that
	`RubyNaming.toMethodName` gives, so existing output does not change.

	Extern classes are not allocated: their members are Ruby's own names. An
	override keeps the name of the member it overrides. Both profiles use the
	same rules.

	Limit: a member that rule 2 fixes to a name another member of the class
	already needs is an error, not a rename (interface `_m` is `m`; a class
	that implements it and also declares `m` must use `@:native`).

	Limit: a parent's member keeps its name when a child class adds the
	property (`_n` in the parent, `var n(get, never)` in the child), so
	`Reflect.field(child, "n")` still reads the parent's field and
	`Reflect.getProperty(child, "_n")` calls the getter of `n`.

	Reflection: `Reflect` and `Dynamic` access convert a Haxe name at run time.
	`reflectionMetadata` lists the members whose Ruby name differs from that
	conversion; the compiler emits them as `__hx_ruby_names` on the class.
	The runtime builds the accessor name of a listed member from its Ruby name;
	see `listAccessorsOfRenamedMembers`.
	A `@:native` member is found by both of its names; see `listNativeNames`.
**/
class RubyMemberNames {
	/**
		Instance method names that Ruby or `hxruby/core.rb` calls on an arbitrary
		object. A Haxe member with one of these names would replace that protocol.
		Names that end in `?`, `!`, or `=` cannot come from a Haxe identifier and
		are not listed.
	**/
	static final RESERVED_INSTANCE = [
		"initialize",
		"initialize_copy",
		"initialize_dup",
		"initialize_clone",
		"send",
		"__send__",
		"public_send",
		"method",
		"public_method",
		"methods",
		"public_methods",
		"singleton_methods",
		"singleton_class",
		"define_singleton_method",
		"hash",
		"inspect",
		"to_s",
		"to_str",
		"to_ary",
		"object_id",
		"__id__",
		"freeze",
		"dup",
		"clone",
		"extend",
		"instance_variable_get",
		"instance_variable_set",
		"instance_variables",
		"instance_eval",
		"instance_exec",
		"method_missing"
	];

	/**
		Singleton method names of every Ruby class object. `def self.name` or
		`def self.new` on a compiled class would break `Module#name`, object
		creation, or Ruby's class-body macros.
	**/
	static final RESERVED_STATIC = [
		"new",
		"allocate",
		"superclass",
		"name",
		"to_s",
		"inspect",
		"hash",
		"send",
		"__send__",
		"public_send",
		"method",
		"public_method",
		"methods",
		"instance_method",
		"instance_methods",
		"public_instance_methods",
		"ancestors",
		"include",
		"extend",
		"prepend",
		"private",
		"public",
		"protected",
		"private_constant",
		"attr",
		"attr_accessor",
		"attr_reader",
		"attr_writer",
		"define_method",
		"alias_method",
		"remove_method",
		"undef_method",
		"module_function",
		"const_get",
		"const_set",
		"constants",
		"const_missing",
		"class_eval",
		"class_exec",
		"module_eval",
		"module_exec",
		"instance_eval",
		"instance_exec",
		"instance_variable_get",
		"instance_variable_set",
		"instance_variables",
		"singleton_class",
		"define_singleton_method",
		"freeze",
		"dup",
		"clone",
		"object_id",
		"__id__",
		"method_missing",
		"inherited",
		"included",
		"extended",
		"prepended",
		"method_added",
		"to_str",
		"to_ary"
	];

	static var cache:Map<String, ClassMemberNames> = [];

	/** Clears the tables; the compiler calls this at the start of each build. **/
	public static function reset():Void {
		cache = [];
	}

	/**
		Returns the allocated Ruby name of member `haxeName` as seen from `owner`,
		or null when no compiled class in the hierarchy allocates it (an extern
		member, or a property without storage). Callers fall back to the default
		`@:native` or `RubyNaming.toMethodName` spelling.
	**/
	public static function lookup(owner:Null<ClassType>, haxeName:String):Null<String> {
		if (owner == null || owner.isExtern) {
			return null;
		}
		var names = namesOf(owner);
		return names.instance.get(haxeName) ?? names.statics.get(haxeName);
	}

	/** The allocated Ruby name for a typed field access, or null (see `lookup`). **/
	public static function forAccess(access:FieldAccess):Null<String> {
		return switch (access) {
			case FInstance(classRef, _, fieldRef) | FStatic(classRef, fieldRef):
				lookup(RubyTypeSnapshots.classOf(classRef), fieldRef.toString());
			case FClosure(owner, fieldRef) if (owner != null):
				lookup(RubyTypeSnapshots.classOf(owner.c), fieldRef.toString());
			case _:
				null;
		}
	}

	/**
		Reports the first collision in `classType`, then a member named `new`
		that would replace construction (a static member, also through a
		concern, or a module member through `@:rubyExtend`); call once for each
		emitted class.
	**/
	public static function validate(classType:ClassType):Void {
		if (classType.isExtern) {
			return;
		}
		var errors = namesOf(classType).errors;
		if (errors.length > 0) {
			Context.error(errors[0].message, errors[0].pos);
		}
		validateClassMethodNew(classType);
	}

	/**
		Stops the build when a static member named `new` (`@:native("new")`)
		would replace the construction of a class that has a constructor.

		Why: Ruby creates an object through the class method `new`: the
		built-in one allocates the object and calls `initialize`, which is the
		Haxe constructor. Haxe compiles `new C(...)` to `C.new(...)`, and Ruby
		callers write the same. A `def self.new` replaces that method, and a
		subclass inherits it, because Ruby looks up class methods through the
		parent classes. Haxe code cannot call the built-in method from the
		replacement (a static method has no `super`). So on a class with a
		constructor the constructor never runs: `new C(1)` runs the static
		method, or fails with ArgumentError when the arguments do not fit.

		Rule: an error at the static member when its class or a parent class
		(an extern parent too) declares a constructor, and otherwise an error
		at the constructor of the first subclass that declares one. A class
		without a constructor in its chain keeps a factory
		named `new`: Haxe cannot construct it, so nothing is replaced. This is
		the Ruby factory pattern, and `test/differential/native_new_method`
		runs it. `Type.createInstance` calls `new` too, so it runs the factory
		for such a class.

		A `@:rubyConcern` emits its static methods in `class_methods`, and
		ActiveSupport::Concern adds them as class methods to each class that
		includes the concern. A static method named `new` there replaces `new`
		on every one of those classes, whose constructors then never run, and
		a concern is made to be included in classes that Ruby or Rails create
		with `new` (models, controllers). So a static method of a concern
		cannot have the Ruby name `new` (haxe_ruby-jlqg.84). A static variable
		of a concern is a variable of the module itself, which has no `new`,
		so it is allowed.

		Ruby `extend` makes each instance method of a module a class method of
		the class, so a member of a compiled `@:rubyModule` or `@:rubyConcern`
		with the Ruby name `new` (a method, or the reader of a variable) that
		`@:rubyExtend` adds to a class replaces `new` in the same way
		(haxe_ruby-jlqg.87). Haxe code cannot reach the built-in `new` from it
		either: a module method has no `super`. The same rule applies, with the
		error at the `@:rubyExtend` entry, or at the constructor of the first
		subclass. The module itself stays valid: `@:rubyInclude` adds the member
		as an instance method, which does not replace anything. A module that
		the extended module includes counts too, because Ruby adds it to the
		class methods as well. An extern module is not checked: it is Ruby's own
		module, whose `new` can call `super` to create the object.

		Not checked: members that Ruby does not define as a class method. An
		`@:rubyExternStub` declaration names a `new` that Ruby already has, an
		extern class is not emitted, and a model scope becomes a Rails `scope`,
		whose name `@:railsScope` checks.
	**/
	static function validateClassMethodNew(classType:ClassType):Void {
		var label = classType.pack.concat([classType.name]).join(".");
		var own = classMethodNew(classType);
		if (own != null && classType.meta.has(":rubyConcern") && own.kind.match(FMethod(_))) {
			Context.error("Static method "
				+ label
				+ "."
				+ sourceNameOf(own)
				+ " of the @:rubyConcern "
				+ classType.name
				+ " cannot have the Ruby name `new`: the concern defines it in `class_methods`, so it would replace "
				+ "the class method `new` of each class that includes "
				+ classType.name
				+ ", and the constructors of those classes would never run. "
				+ "Give the method another Ruby name with @:native(\"...\").",
				own.pos);
			return;
		}
		if (own != null) {
			if (hasConstructor(classType)) {
				Context.error("Static member "
					+ label
					+ "."
					+ sourceNameOf(own)
					+ " cannot have the Ruby name `new`: it would replace "
					+ label
					+ ".new, the class method that creates the object, so `new "
					+ classType.name
					+ "(...)` would call this member and the constructor would never run. "
					+ "Give the member another Ruby name with @:native(\"...\"). "
					+ "A static member named `new` is allowed only on a class without a constructor, as a factory.",
					own.pos);
			}
			return;
		}
		var extended = extendedMethodNew(classType);
		if (extended != null) {
			if (hasConstructor(classType)) {
				var member = extendedMemberLabel(extended);
				var included = extended.module == extended.extended ? "" : ", which " + extended.extended.name + " includes,";
				Context.error("@:rubyExtend("
					+ extended.extended.name
					+ ") would replace "
					+ label
					+ ".new, the class method that creates the object: `extend` makes each instance member of "
					+ extended.extended.name
					+ " a class method of "
					+ classType.name
					+ ", and "
					+ member
					+ included
					+ " has the Ruby name `new`, so `new "
					+ classType.name
					+ "(...)` would call it and the constructor would never run. "
					+ "Give "
					+ member
					+ " another Ruby name with @:native(\"...\"). "
					+ "A module with a member named `new` can be included with @:rubyInclude, or extended into a class without a constructor.",
					extended.pos);
			}
			return;
		}
		if (classType.constructor == null) {
			return;
		}
		// Report at the first class below the member that has a constructor: an
		// owner with a constructor reports above, and so does a parent between.
		var parent = classType.superClass;
		while (parent != null) {
			var ancestor = RubyTypeSnapshots.classOf(parent.t);
			var inherited = ancestor.isExtern ? null : classMethodNew(ancestor);
			var inheritedExtend = ancestor.isExtern || inherited != null ? null : extendedMethodNew(ancestor);
			if ((inherited != null || inheritedExtend != null) && !hasConstructor(ancestor)) {
				var owner = ancestor.pack.concat([ancestor.name]).join(".");
				var source = owner + "." + (inherited == null ? "" : sourceNameOf(inherited)) + " defines with @:native(\"new\")";
				if (inheritedExtend != null) {
					var member = extendedMemberLabel(inheritedExtend);
					source = owner + " gets from " + member + " through @:rubyExtend(" + inheritedExtend.extended.name + ")";
				}
				Context.error("The constructor of "
					+ label
					+ " would never run: `new "
					+ classType.name
					+ "(...)` compiles to "
					+ label
					+ ".new, and Ruby finds the class method `new` that "
					+ source
					+ ", because a class inherits the class methods of its parent. "
					+ "Give that member another Ruby name, or remove the constructor of "
					+ label
					+ ".",
					classType.constructor.get().pos);
				return;
			}
			if (inherited != null || inheritedExtend != null || ancestor.constructor != null) {
				return;
			}
			parent = ancestor.superClass;
		}
	}

	/**
		The member of a compiled module that a `@:rubyExtend` entry of
		`classType` adds as the class method `new`, or null. The module is
		resolved from the entry as `RubyCompiler` resolves it for `extend`.
	**/
	static function extendedMethodNew(classType:ClassType):Null<ExtendedNew> {
		for (entry in classType.meta.extract(":rubyExtend")) {
			var module = mixinContract(entry, classType);
			var found = module == null ? null : moduleMemberNew(module, module, entry.pos, []);
			if (found != null) {
				return found;
			}
		}
		return null;
	}

	/**
		The instance member that compiled module `module` defines, or gets from
		a module it includes or prepends, with the Ruby name `new`, or null.
		`seen` stops a cycle of includes.
	**/
	static function moduleMemberNew(extended:ClassType, module:ClassType, pos:Position, seen:Array<String>):Null<ExtendedNew> {
		var key = module.module + "." + module.name;
		var isModule = module.meta.has(":rubyModule") || module.meta.has(":rubyConcern");
		if (module.isExtern || !isModule || seen.indexOf(key) != -1) {
			return null;
		}
		seen.push(key);
		var instance = namesOf(module).instance;
		for (field in module.fields.get()) {
			if (instance.get(field.name) != "new" || !occupiesRubyName(field) || field.meta.has(":rubyExternStub")) {
				continue;
			}
			// A method without a body (`extern` on the field) is not emitted.
			if (!field.kind.match(FMethod(_)) || field.expr() != null) {
				return {
					extended: extended,
					module: module,
					field: field,
					pos: pos
				};
			}
		}
		for (metaName in [":rubyInclude", ":rubyPrepend"]) {
			for (entry in module.meta.extract(metaName)) {
				var included = mixinContract(entry, module);
				var found = included == null ? null : moduleMemberNew(extended, included, pos, seen);
				if (found != null) {
					return found;
				}
			}
		}
		return null;
	}

	/** `Module.member` as written in Haxe source. **/
	static function extendedMemberLabel(extended:ExtendedNew):String {
		return extended.module.pack.concat([extended.module.name, sourceNameOf(extended.field)]).join(".");
	}

	/**
		Ruby names each mixin while loading the class. Use the same contracts
		to decide which constants Rails keeps and which files load first.
	**/
	public static function eachMixin(owner:ClassType, visit:ClassType->Void):Void {
		for (name in [":rubyInclude", ":rubyPrepend", ":rubyExtend"]) {
			for (entry in owner.meta.extract(name)) {
				var mixin = mixinContract(entry, owner);
				if (mixin != null)
					visit(mixin);
			}
		}
	}

	/**
		The class or module that a `@:rubyInclude`, `@:rubyPrepend`, or
		`@:rubyExtend` entry of `owner` names: the path as written, or a type of
		that name in the module of `owner`, as `RubyCompiler` resolves it.
	**/
	static function mixinContract(entry:MetadataEntry, owner:ClassType):Null<ClassType> {
		if (entry.params == null || entry.params.length == 0) {
			return null;
		}
		var path = TypeNames.pathOf(entry.params[0]);
		return path == null ? null : TypeNames.metadataClass(path, owner);
	}

	/** The static member that this compiled class defines as the Ruby class method `new`, or null. **/
	static function classMethodNew(classType:ClassType):Null<ClassField> {
		var statics = namesOf(classType).statics;
		for (field in classType.statics.get()) {
			if (statics.get(field.name) != "new" || !occupiesRubyName(field)) {
				continue;
			}
			if (field.meta.has(":rubyExternStub") || field.meta.has(":railsScope") || field.meta.has(":railsDefaultScope")) {
				continue;
			}
			// A method without a body (`extern` on the field) is not emitted.
			if (field.kind.match(FMethod(_)) && field.expr() == null) {
				continue;
			}
			return field;
		}
		return null;
	}

	/**
		True when `classType` or a parent class has a constructor. Haxe gives a
		class without one the constructor of its parent, so this is usually the
		class's own `constructor`; the walk also covers a class that Haxe did
		not give one.
	**/
	static function hasConstructor(classType:ClassType):Bool {
		var current:Null<ClassType> = classType;
		while (current != null) {
			if (current.constructor != null) {
				return true;
			}
			current = current.superClass == null ? null : RubyTypeSnapshots.classOf(current.superClass.t);
		}
		return false;
	}

	/**
		The `def self.__hx_ruby_names` declaration that follows the class's
		reflection metadata, or nothing when every member of `classType` has the
		name the runtime conversion computes. Keys are Haxe names and values are
		Ruby names, sorted for stable output.
	**/
	public static function reflectionMetadata(classType:ClassType):Array<RubyStatement> {
		if (classType.isExtern) {
			return [];
		}
		var names = namesOf(classType);
		var instance = table(names.reflectedInstance);
		var statics = table(names.reflectedStatics);
		if (instance.length == 0 && statics.length == 0) {
			return [];
		}
		var tables = RubySymbolHash([
			{key: "instance", value: RubyHash(instance)},
			{key: "static", value: RubyHash(statics)}
		]);
		return [
			RubyComment("Members whose Ruby name is not the default for their Haxe name; HXRuby reflection reads this."),
			RubySingletonMethodDecl("__hx_ruby_names", [], [RubyExprStatement(tables)])
		];
	}

	static function table(names:Map<String, String>):Array<RubyHashField> {
		var keys = [for (key in names.keys()) key];
		keys.sort(Reflect.compare);
		return [for (key in keys) {key: key, value: RubyString(names.get(key))}];
	}

	static function namesOf(classType:ClassType):ClassMemberNames {
		var key = classType.module + "." + classType.name;
		var cached = cache.get(key);
		if (cached != null) {
			return cached;
		}
		var names:ClassMemberNames = {
			instance: [],
			statics: [],
			reflectedInstance: [],
			reflectedStatics: [],
			instanceProperties: [],
			errors: []
		};
		// Store before allocation so a cyclic interface or constraint graph ends.
		cache.set(key, names);
		var label = classType.pack.concat([classType.name]).join(".");

		// Inherited instance members keep their names: a call through the parent
		// type and a call through this type must reach one Ruby method.
		var parents:Array<ClassType> = [];
		if (classType.superClass != null) {
			parents.push(RubyTypeSnapshots.classOf(classType.superClass.t));
		}
		if (classType.isInterface && classType.interfaces != null) {
			for (extended in classType.interfaces) {
				parents.push(extended.t.get());
			}
		}
		for (parent in parents) {
			if (parent.isExtern) {
				continue;
			}
			var parentNames = namesOf(parent);
			for (haxeName => rubyName in parentNames.instance) {
				names.instance.set(haxeName, rubyName);
			}
			for (haxeName => rubyName in parentNames.reflectedInstance) {
				names.reflectedInstance.set(haxeName, rubyName);
			}
			for (rubyName => haxeName in parentNames.instanceProperties) {
				names.instanceProperties.set(rubyName, haxeName);
			}
		}

		var interfaces = classType.isInterface ? [] : implementedInterfaces(classType, []);
		allocate(label, classType.fields.get(), false, names, names.instance, names.reflectedInstance, names.instanceProperties,
			(haxeName) -> externAncestorName(classType, haxeName) ?? interfaceName(interfaces, haxeName));
		allocate(label, classType.statics.get(), true, names, names.statics, names.reflectedStatics, [], (_) -> null);
		return names;
	}

	static function allocate(label:String, fields:Array<ClassField>, isStatic:Bool, names:ClassMemberNames, table:Map<String, String>,
			reflected:Map<String, String>, properties:Map<String, String>, fixedName:String->Null<String>):Void {
		var reserved = isStatic ? RESERVED_STATIC : RESERVED_INSTANCE;
		var kind = isStatic ? "Static members" : "Members";
		// Ruby name -> the Haxe member that owns it in this class.
		var taken:Map<String, String> = [];
		for (haxeName => rubyName in table) {
			taken.set(rubyName, haxeName);
		}
		function collide(first:String, second:String, rubyName:String, pos:Position):Void {
			names.errors.push({message: kind
				+ " `"
				+ first
				+ "` and `"
				+ second
				+ "` of "
				+ label
				+ " both compile to the Ruby method name `"
				+ rubyName
				+ "`. Rename one of them, or give one an explicit Ruby name with @:native(\"...\").",
				pos: pos
			});
		}
		function assign(haxeName:String, rubyName:String, pos:Position, isExplicit:Bool):Void {
			var owner = taken.get(rubyName);
			if (owner != null && owner != haxeName) {
				collide(owner, haxeName, rubyName, pos);
				return;
			}
			taken.set(rubyName, haxeName);
			table.set(haxeName, rubyName);
			if (!isExplicit && rubyName != RubyNaming.toMethodName(haxeName)) {
				reflected.set(haxeName, rubyName);
			}
		}

		var candidates:Array<MemberCandidate> = [];
		// Haxe stores a field under its `@:native` name, so two fields with one
		// `@:native` value arrive here with one `name`. Key -> source spelling.
		var declared:Map<String, String> = [];
		for (field in fields) {
			if (isStoragelessProperty(field)) {
				properties.set(nativeName(field) ?? RubyNaming.toMethodName(field.name), field.name);
			}
		}
		for (field in fields) {
			if (!occupiesRubyName(field)) {
				// A property without storage has no Ruby member of its own; only
				// its accessors do.
				continue;
			}
			var sourceName = sourceNameOf(field);
			if (declared.exists(field.name)) {
				collide(declared.get(field.name), sourceName, field.name, field.pos);
				continue;
			}
			declared.set(field.name, sourceName);
			if (table.exists(field.name)) {
				// An override keeps the inherited name.
				continue;
			}
			var explicit = nativeName(field) ?? fixedName(field.name);
			if (explicit != null) {
				// Haxe already stores a `@:native` member under its Ruby name; a name
				// taken from an interface or a Ruby parent still needs reflection.
				assign(field.name, explicit, field.pos, nativeName(field) != null);
				continue;
			}
			var base = RubyNaming.toMethodName(field.name);
			candidates.push({haxeName: field.name, base: reserved.indexOf(base) == -1 ? base : base + "_", pos: field.pos});
		}

		var groups:Map<String, Array<MemberCandidate>> = [];
		var order:Array<String> = [];
		for (candidate in candidates) {
			if (!groups.exists(candidate.base)) {
				groups.set(candidate.base, []);
				order.push(candidate.base);
			}
			groups.get(candidate.base).push(candidate);
		}
		for (base in order) {
			var group = groups.get(base);
			if (group.length == 1 && !taken.exists(base) && !properties.exists(base)) {
				assign(group[0].haxeName, base, group[0].pos, false);
				continue;
			}
			// Collision: every member of the group takes its own Haxe spelling
			// (`__method__` next to `method`). A spelling that is a keyword or a
			// reserved name still gets the trailing underscore; `assign` reports
			// two members that end with one name (`nil` and `nil_`).
			for (candidate in group) {
				var spelling = RubyNaming.toMethodNameKeepingEdgeUnderscores(candidate.haxeName);
				var isReserved = RubyNaming.isKeyword(spelling) || reserved.indexOf(spelling) != -1;
				assign(candidate.haxeName, isReserved ? spelling + "_" : spelling, candidate.pos, false);
			}
		}
		listNativeNames(fields, declared, table, reflected);
		listAccessorsOfRenamedMembers(table, reflected);
	}

	/**
		Lists the names that reflection must know for a `@:native` member. Haxe
		stores such a field under its native name, and every target finds it by
		that name only. This target also lists it by its Haxe name
		(`Type.getInstanceFields`, `Reflect.fields`), so that name must find the
		member too: else `haxe.Json.stringify` writes null for it, and
		`Reflect.copy` and `haxe.Serializer` leave it out.

		A native name wins over the Haxe name of another member, as in Haxe. A
		name is listed only when the run-time conversion gives another Ruby
		name (`rubyFn` would become `ruby_fn`).

		Limit: a method with a Ruby name such as `ready?` or `save!` is not
		listed. The runtime reads, writes, and deletes a member by name through
		`@name`, and Ruby has no such variable name. A variable with a function
		type and a `dynamic` method are not listed either: `Reflect.fields` would
		name them, and `haxe.Serializer`, which stops at a function, would refuse
		an object that 1.x serializes.
	**/
	static function listNativeNames(fields:Array<ClassField>, declared:Map<String, String>, table:Map<String, String>, reflected:Map<String, String>):Void {
		for (field in fields) {
			if (nativeName(field) == null || !declared.exists(field.name) || isInlineVar(field) || !PLAIN_NAME.match(field.name) || holdsFunction(field)) {
				continue;
			}
			var sourceName = sourceNameOf(field);
			for (name in [field.name, sourceName]) {
				if ((name == field.name || !table.exists(name)) && RubyNaming.toMethodName(name) != table.get(field.name)) {
					reflected.set(name, table.get(field.name));
				}
			}
		}
	}

	static function holdsFunction(field:ClassField):Bool {
		return switch (field.kind) {
			case FMethod(kind): kind == MethDynamic;
			case FVar(_, _): haxe.macro.TypeTools.follow(field.type).match(TFun(_, _));
		}
	}

	static final PLAIN_NAME = ~/^[A-Za-z_][A-Za-z0-9_]*$/;

	/** True for a `static inline var`: every use has its value, so it has no Ruby member. **/
	public static function isInlineVar(field:ClassField):Bool {
		return field.kind.match(FVar(AccInline, _));
	}

	/**
		`Reflect.getProperty(o, "_v")` looks for the accessor `get__v`. The
		run-time name conversion would make that `get_v`, the getter of another
		property, so the runtime builds the accessor of a listed member from the
		member's Ruby name: `get_` + `_v`. A listed member whose real accessor
		has another Ruby name (`hash` is `hash_`, its getter is `get_hash`) gets
		that accessor listed too.
	**/
	static function listAccessorsOfRenamedMembers(table:Map<String, String>, reflected:Map<String, String>):Void {
		for (haxeName => rubyName in reflected.copy()) {
			for (prefix in ["get_", "set_"]) {
				var accessor = table.get(prefix + haxeName);
				if (accessor != null && accessor != prefix + rubyName) {
					reflected.set(prefix + haxeName, accessor);
				}
			}
		}
	}

	/** Every interface `classType` implements, directly or through a parent. **/
	static function implementedInterfaces(classType:ClassType, out:Array<ClassType>):Array<ClassType> {
		if (classType.interfaces != null) {
			for (implemented in classType.interfaces) {
				var target = RubyTypeSnapshots.classOf(implemented.t);
				out.push(target);
				implementedInterfaces(target, out);
			}
		}
		if (!classType.isInterface && classType.superClass != null) {
			implementedInterfaces(RubyTypeSnapshots.classOf(classType.superClass.t), out);
		}
		return out;
	}

	static function interfaceName(interfaces:Array<ClassType>, haxeName:String):Null<String> {
		for (target in interfaces) {
			var declared = target.isExtern ? externMemberName(target, haxeName) : namesOf(target).instance.get(haxeName);
			if (declared != null) {
				return declared;
			}
		}
		return null;
	}

	/**
		The Ruby name of `haxeName` when an extern ancestor declares it. A Haxe
		class that extends a Ruby class and overrides `inspect` or `freeze` means
		Ruby's method, so the reserved-name rule must not rename the override.
	**/
	static function externAncestorName(classType:ClassType, haxeName:String):Null<String> {
		var parent = classType.superClass;
		while (parent != null) {
			var ancestor = RubyTypeSnapshots.classOf(parent.t);
			if (ancestor.isExtern) {
				var declared = externMemberName(ancestor, haxeName);
				if (declared != null) {
					return declared;
				}
			}
			parent = ancestor.superClass;
		}
		return null;
	}

	static function externMemberName(target:ClassType, haxeName:String):Null<String> {
		for (field in target.fields.get()) {
			if (field.name == haxeName) {
				return nativeName(field) ?? RubyNaming.toMethodName(haxeName);
			}
		}
		return null;
	}

	/**
		True when the field becomes a Ruby method or accessor. A property that
		is read or written only through accessors has no storage (unless
		`@:isVar` asks for it), so only `get_x`/`set_x` exist in Ruby.
	**/
	static function occupiesRubyName(field:ClassField):Bool {
		return switch (field.kind) {
			case FMethod(MethMacro): false;
			case FMethod(_): true;
			case FVar(AccCall, AccCall | AccNever | AccNo) | FVar(AccNever | AccNo, AccCall): field.meta.has(":isVar");
			case FVar(_, _): true;
		}
	}

	/** True for `var v(get, set)` and its one-sided forms without `@:isVar`. **/
	static function isStoragelessProperty(field:ClassField):Bool {
		return field.kind.match(FVar(_, _)) && !occupiesRubyName(field);
	}

	/** The name written in Haxe source; `@:realPath` keeps it under `@:native`. **/
	static function sourceNameOf(field:ClassField):String {
		var entries = field.meta.extract(":realPath");
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length == 0) {
			return field.name;
		}
		return switch (entries[0].params[0].expr) {
			case EConst(CString(value, _)) if (value.length > 0): value;
			case _: field.name;
		}
	}

	static function nativeName(field:ClassField):Null<String> {
		return nativeNameOf(field.meta);
	}

	/** The first argument of `@:native(...)` on a type or field, or null. **/
	public static function nativeNameOf(meta:Null<haxe.macro.Type.MetaAccess>):Null<String> {
		if (meta == null || meta.extract == null) {
			return null;
		}
		var entries = meta.extract(":native");
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length == 0) {
			return null;
		}
		return switch (entries[0].params[0].expr) {
			case EConst(CString(value, _)) | EConst(CIdent(value)) if (value.length > 0): value;
			case _: null;
		}
	}
}
#end
