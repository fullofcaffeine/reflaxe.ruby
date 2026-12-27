package reflaxe.ruby;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.ModuleType;
import haxe.macro.TypedExprTools;
import reflaxe.helpers.ModuleTypeHelper;
import reflaxe.helpers.TypeHelper;
import reflaxe.ruby.compiler.RubyFieldBodies;
import reflaxe.ruby.compiler.RubyStageTimes;
import reflaxe.ruby.compiler.RubyTypeSnapshots;

/**
	Finds the `@:rubyRequire` and `@:rubyRequireRelative` metadata of every
	type that one module refers to, and adds them to a `RequireRegistry`.

	Ownership: this is the only reader of referenced types for `require`
	lines. It replaces Reflaxe's `TypeUsageTracker` (the `trackUsedTypes`
	option), which built a map of usage levels that the Ruby target never
	read, made an identity string for each type reference, and made the
	compiler read the metadata of each type again for each usage level.

	Contract: the set of types is the set that `TypeUsageTracker` found, in
	the same order, so the `require` lines do not change. The rules that look
	unusual are from that tracker and are kept on purpose:

	- A type alias gives its own declaration and is not followed.
	- A lazy or bound type gives its declaration, but not its type
	  parameters.
	- An abstract also gives the types of its underlying type.
	- `Dynamic<T>` does not give `T`, except inside the first function or
	  structure type of each printed form (see `firstOfPrintedForm`).

	One type of that set is not read: the typedef that Haxe makes for a type
	used as a value (see `isValueTypedef`). It has no metadata, so it never
	gave a `require`.

	Speed: a type is read once for each module, and its metadata once for
	each build. Both memos use `ModuleTypeHelper.memoKey`, which is `null` for
	a type that shares its printed path with another type. Such a type takes
	the slow path that reads the declaration, as before.
**/
class RubyRequireCollector {
	/** Require metadata of one declaration, for the current build. **/
	static var requiresByType:Map<String, RequireRegistry> = [];

	/** The underlying type of one abstract, for the current build. **/
	static var underlyingByAbstract:Map<String, Type> = [];

	/** The type parameters of one class, for the current build. **/
	static var paramsByClass:Map<String, Array<Type>> = [];

	/** Shared entry for a declaration that has no require metadata. **/
	static final NO_REQUIRES = new RequireRegistry();

	/**
		Drops the per-build memos. `RubyCompiler.onCompileStart` calls this,
		so a compile server never serves an entry from an earlier compile.
		The memos hold typed values of one compile, and a later compile can
		give the same path to a changed declaration.
	**/
	public static function reset():Void {
		requiresByType = [];
		underlyingByAbstract = [];
		paramsByClass = [];
	}

	/** Adds the requires of every type that `moduleType` refers to. **/
	public static function collect(target:RequireRegistry, moduleType:Null<ModuleType>):Void {
		if (moduleType != null) {
			var section = RubyStageTimes.enter(RubyStageSection.RequireCollection);
			new RubyRequireCollector(target).addModule(moduleType);
			RubyStageTimes.leave(section);
		}
	}

	final target:RequireRegistry;

	/** Declarations that this module already gave. **/
	final seen:Map<String, Bool> = [];

	/**
		The printed paths of the declarations in `seen`, by kind. Nine of ten
		type references name a declaration that the module already gave, so
		`addType` tests the path before it makes a memo key. Only a path that
		has a memo key is here: it names one declaration in this build.
	**/
	final seenClasses:Map<String, Bool> = [];

	final seenAbstracts:Map<String, Bool> = [];
	final seenEnums:Map<String, Bool> = [];
	final seenTypedefs:Map<String, Bool> = [];

	/** Classes whose static access this module already gave. **/
	final seenStaticOwners:Map<String, Bool> = [];

	/**
		The text of each structure type that this module already gave, such as
		`{ name : String, id : Int }`.

		A structure type has no name to remember it by, and `get` encodes all
		its fields again for each occurrence. Its text names each type in it by
		path. So the same text gives the same declarations, unless one of the
		paths is not unique (`unkeyedTypes`). Such a structure is read each time.
	**/
	final seenStructures:Map<String, Bool> = [];

	/** Counts the references to a type whose printed path is not unique. **/
	var unkeyedTypes = 0;

	/** Printed forms of the function and structure types already read past `Dynamic<T>`. **/
	final readPastDynamic:Map<String, Bool> = [];

	final visitExpr:TypedExpr->Void;

	function new(target:RequireRegistry) {
		this.target = target;
		visitExpr = addExpr;
	}

	function addModule(moduleType:ModuleType):Void {
		switch (moduleType) {
			case TClassDecl(classRef):
				var classType = RubyTypeSnapshots.classOf(classRef);
				if (classType.superClass != null) {
					addModuleType(TClassDecl(classType.superClass.t));
					addTypes(classType.superClass.params);
				}
				for (parent in classType.interfaces) {
					addModuleType(TClassDecl(parent.t));
					addTypes(parent.params);
				}
				if (classType.constructor != null) {
					addField(classType, classType.constructor.get(), false);
				}
				for (field in classType.fields.get()) {
					addField(classType, field, false);
				}
				for (field in classType.statics.get()) {
					addField(classType, field, true);
				}
				if (classType.init != null) {
					addExpr(classType.init);
				}
			case TEnumDecl(enumRef):
				var constructs = enumRef.get().constructs;
				for (name in constructs.keys()) {
					var construct = constructs.get(name);
					if (construct != null) {
						addSignature(construct.type);
					}
				}
			case TTypeDecl(typeRef):
				addType(typeRef.get().type);
			case TAbstract(_):
				addType(underlyingType(moduleType, ModuleTypeHelper.memoKey(moduleType)));
		}
	}

	/**
		A method gives the types of its signature and of its body.

		`RubyFieldBodies` returns the body without the `TFunction` node around
		it. That node has the type of the field itself (the Haxe typer gives
		both one type), so the field type stands for it.
	**/
	function addField(owner:ClassType, field:ClassField, isStatic:Bool):Void {
		if (field.kind.match(FMethod(_)) && field.type.match(TFun(_, _))) {
			var body = RubyFieldBodies.codeOf(owner, field, isStatic);
			if (body == null) {
				addSignature(field.type);
			} else {
				addType(field.type);
				addExpr(body);
			}
			return;
		}
		var expr = field.expr();
		if (expr != null) {
			addExpr(expr);
		}
		switch (field.kind) {
			case FVar(_, _):
				addType(field.type);
			case FMethod(_):
				addSignature(field.type);
		}
	}

	/** The argument and return types of a method or enum constructor. **/
	function addSignature(type:Type):Void {
		switch (type) {
			case TFun(args, ret):
				for (arg in args) {
					addType(arg.t);
				}
				addType(ret);
			case _:
		}
	}

	function addExpr(expr:TypedExpr):Void {
		switch (expr.expr) {
			case TField(_, FStatic(classRef, _)):
				addStaticOwner(classRef);
				addType(expr.t);
			case TNew(classRef, params, _):
				addModuleType(TClassDecl(classRef));
				addTypes(params);
			case TVar(variable, _):
				addType(variable.t);
			case _:
				addType(expr.t);
		}
		TypedExprTools.iter(expr, visitExpr);
	}

	/**
		A static access gives the class and its own type parameters. Reading
		the parameters needs the declaration, so the build keeps them.
	**/
	function addStaticOwner(classRef:Ref<ClassType>):Void {
		var moduleType = TClassDecl(classRef);
		var key = ModuleTypeHelper.memoKey(moduleType);
		if (key == null) {
			addModuleType(moduleType);
			addTypes(TypeHelper.getParams(TypeHelper.fromModuleType(moduleType)));
			return;
		}
		if (seenStaticOwners.exists(key)) {
			return;
		}
		seenStaticOwners.set(key, true);
		addModuleType(moduleType);
		var params = paramsByClass.get(key);
		if (params == null) {
			params = TypeHelper.getParams(TypeHelper.fromModuleType(moduleType)) ?? [];
			paramsByClass.set(key, params);
		}
		addTypes(params);
	}

	function addTypes(types:Null<Array<Type>>, pastDynamic:Bool = false):Void {
		if (types != null && types.length > 0) {
			for (type in types) {
				addType(type, pastDynamic);
			}
		}
	}

	/**
		Adds every declaration in `type`. With `pastDynamic` it also adds the
		metadata of the declarations below `Dynamic<T>` and lazy types (see
		`firstOfPrintedForm`).
	**/
	function addType(type:Null<Type>, pastDynamic:Bool = false):Void {
		if (type == null) {
			return;
		}
		switch (type) {
			case TInst(classRef, params):
				var path = classRef.toString();
				if (!seenClasses.exists(path) && addModuleType(TClassDecl(classRef))) {
					seenClasses.set(path, true);
				}
				addTypes(params, pastDynamic);
			case TAbstract(abstractRef, params):
				var path = abstractRef.toString();
				if (!seenAbstracts.exists(path) && addModuleType(TAbstract(abstractRef))) {
					seenAbstracts.set(path, true);
				}
				addTypes(params, pastDynamic);
			case TEnum(enumRef, params):
				var path = enumRef.toString();
				if (!seenEnums.exists(path) && addModuleType(TEnumDecl(enumRef))) {
					seenEnums.set(path, true);
				}
				addTypes(params, pastDynamic);
			case TType(typeRef, params):
				var path = typeRef.toString();
				if (!seenTypedefs.exists(path) && !isValueTypedef(typeRef, path) && addModuleType(TTypeDecl(typeRef))) {
					seenTypedefs.set(path, true);
				}
				addTypes(params, pastDynamic);
			case TFun(args, ret):
				var readPast = (hasPartBehindDynamic(type) && firstOfPrintedForm(type)) || pastDynamic;
				for (arg in args) {
					addType(arg.t, readPast);
				}
				addType(ret, readPast);
			case TAnonymous(anonRef):
				var readPast = firstOfPrintedForm(type) || pastDynamic;
				var text = anonRef.toString();
				if (!readPast && seenStructures.exists(text)) {
					return;
				}
				var unkeyedBefore = unkeyedTypes;
				for (field in anonRef.get().fields) {
					addType(field.type, readPast);
				}
				if (unkeyedTypes == unkeyedBefore) {
					seenStructures.set(text, true);
				}
			case TLazy(_) | TMono(_):
				var moduleType = TypeHelper.toModuleType(type);
				if (moduleType != null) {
					addModuleType(moduleType);
				}
				if (pastDynamic) {
					target.collectType(type);
				}
			case TDynamic(inner):
				if (pastDynamic) {
					target.collectType(inner);
				}
		}
	}

	/** Returns true when the declaration has a memo key, so its path names no other declaration. **/
	function addModuleType(moduleType:ModuleType):Bool {
		var key = ModuleTypeHelper.memoKey(moduleType);
		if (key == null) {
			addUnkeyedModuleType(moduleType);
			return false;
		}
		if (seen.exists(key)) {
			return true;
		}
		seen.set(key, true);
		var requires = requiresByType.get(key);
		if (requires == null) {
			requires = declaredRequires(ModuleTypeHelper.getCommonData(moduleType));
			requiresByType.set(key, requires);
		}
		if (requires != NO_REQUIRES) {
			target.addAll(requires);
		}
		switch (moduleType) {
			case TAbstract(_):
				addType(underlyingType(moduleType, key));
			case _:
		}
		return true;
	}

	/**
		The path for a type whose printed path is not unique in this build:
		a type parameter, or one of two externs with the same `@:native` name.
		It reads the declaration each time and uses Reflaxe's identity string.
	**/
	function addUnkeyedModuleType(moduleType:ModuleType):Void {
		unkeyedTypes++;
		var id = "#" + ModuleTypeHelper.getUniqueId(moduleType);
		if (seen.exists(id)) {
			return;
		}
		seen.set(id, true);
		target.collectMeta(ModuleTypeHelper.getCommonData(moduleType).meta);
		switch (moduleType) {
			case TAbstract(_):
				addType(underlyingType(moduleType, null));
			case _:
		}
	}

	/**
		True for the typedef that Haxe makes for a type used as a value: the
		type of `Todo` in `Todo.where(...)` or `var c = Todo` is a typedef
		named `Class<models.Todo>` (`Enum<...>` and `Abstract<...>` for the
		other kinds). The Haxe typer makes one for each such expression, with
		no metadata, so reading it never adds a require. Its path is not a
		type of the build, so `addModuleType` took the slow path and read the
		declaration again for every static access: 1,068 of the 1,384
		slow-path reads of a todo app compile.

		The name check is safe: `<` cannot occur in the name of a declared
		typedef. A type of the build that prints such a path anyway (an
		unusual `@:native` name) has a memo key and keeps the normal path.
	**/
	static function isValueTypedef(typeRef:Ref<DefType>, path:String):Bool {
		return (StringTools.startsWith(path, "Class<")
			|| StringTools.startsWith(path, "Enum<")
			|| StringTools.startsWith(path, "Abstract<"))
			&& ModuleTypeHelper.memoKey(TTypeDecl(typeRef)) == null;
	}

	static function declaredRequires(data:BaseType):RequireRegistry {
		var requires = new RequireRegistry();
		requires.collectMeta(data.meta);
		return requires.isEmpty() ? NO_REQUIRES : requires;
	}

	static function underlyingType(abstractType:ModuleType, key:Null<String>):Type {
		if (key == null) {
			return Context.followWithAbstracts(TypeHelper.fromModuleType(abstractType));
		}
		var underlying = underlyingByAbstract.get(key);
		if (underlying == null) {
			underlying = Context.followWithAbstracts(TypeHelper.fromModuleType(abstractType));
			underlyingByAbstract.set(key, underlying);
		}
		return underlying;
	}

	/**
		True for the first function or structure type of each printed form in
		this module. The walk reads that type also below `Dynamic<T>` and
		behind lazy types, with `RequireRegistry.collectType`. Reflaxe kept one
		such type for each printed form (`Std.string`), and every structure type
		prints the same text, so only the first of each form was read that way.
		This keeps that rule, because a wider rule could add a `require` line.
	**/
	function firstOfPrintedForm(type:Type):Bool {
		var printed = Std.string(type);
		if (readPastDynamic.exists(printed)) {
			return false;
		}
		readPastDynamic.set(printed, true);
		return true;
	}

	/**
		True when a walk with `pastDynamic` can find a type that a plain walk
		does not: below a `Dynamic<T>`, a lazy type or a structure type.
		Other function types do not need the printed form.
	**/
	static function hasPartBehindDynamic(type:Type):Bool {
		return switch (type) {
			case TFun(args, ret):
				for (arg in args) {
					if (hasPartBehindDynamic(arg.t)) {
						return true;
					}
				}
				hasPartBehindDynamic(ret);
			case TInst(_, params) | TEnum(_, params) | TType(_, params) | TAbstract(_, params):
				for (param in params) {
					if (hasPartBehindDynamic(param)) {
						return true;
					}
				}
				false;
			case TDynamic(inner):
				inner != null;
			case TAnonymous(_) | TLazy(_):
				true;
			case TMono(_):
				false;
		}
	}
}
#end
