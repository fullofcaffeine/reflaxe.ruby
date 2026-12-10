package reflaxe.ruby;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.ModuleType;
import haxe.macro.TypedExprTools;
import reflaxe.helpers.ModuleTypeHelper;
import reflaxe.helpers.TypeHelper;
import reflaxe.ruby.compiler.RubyStageTimes;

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
	  structure type of each printed form (see `readPastDynamicOnce`).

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

	/** Classes whose static access this module already gave. **/
	final seenStaticOwners:Map<String, Bool> = [];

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
				var classType = classRef.get();
				if (classType.superClass != null) {
					addModuleType(TClassDecl(classType.superClass.t));
					addTypes(classType.superClass.params);
				}
				for (parent in classType.interfaces) {
					addModuleType(TClassDecl(parent.t));
					addTypes(parent.params);
				}
				if (classType.constructor != null) {
					addField(classType.constructor.get());
				}
				for (field in classType.fields.get()) {
					addField(field);
				}
				for (field in classType.statics.get()) {
					addField(field);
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

	function addField(field:ClassField):Void {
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

	function addTypes(types:Null<Array<Type>>):Void {
		if (types != null) {
			for (type in types) {
				addType(type);
			}
		}
	}

	function addType(type:Null<Type>):Void {
		if (type == null) {
			return;
		}
		switch (type) {
			case TInst(classRef, params):
				addModuleType(TClassDecl(classRef));
				addTypes(params);
			case TAbstract(abstractRef, params):
				addModuleType(TAbstract(abstractRef));
				addTypes(params);
			case TEnum(enumRef, params):
				addModuleType(TEnumDecl(enumRef));
				addTypes(params);
			case TType(typeRef, params):
				if (!isValueTypedef(typeRef)) {
					addModuleType(TTypeDecl(typeRef));
				}
				addTypes(params);
			case TFun(args, ret):
				if (hasPartBehindDynamic(type)) {
					readPastDynamicOnce(type);
				}
				for (arg in args) {
					addType(arg.t);
				}
				addType(ret);
			case TAnonymous(anonRef):
				readPastDynamicOnce(type);
				for (field in anonRef.get().fields) {
					addType(field.type);
				}
			case TLazy(_) | TMono(_):
				var moduleType = TypeHelper.toModuleType(type);
				if (moduleType != null) {
					addModuleType(moduleType);
				}
			case TDynamic(_):
		}
	}

	function addModuleType(moduleType:ModuleType):Void {
		var key = ModuleTypeHelper.memoKey(moduleType);
		if (key == null) {
			addUnkeyedModuleType(moduleType);
			return;
		}
		if (seen.exists(key)) {
			return;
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
	}

	/**
		The path for a type whose printed path is not unique in this build:
		a type parameter, or one of two externs with the same `@:native` name.
		It reads the declaration each time and uses Reflaxe's identity string.
	**/
	function addUnkeyedModuleType(moduleType:ModuleType):Void {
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
	static function isValueTypedef(typeRef:Ref<DefType>):Bool {
		var path = typeRef.toString();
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
		`RequireRegistry.collectType` also reads `T` in `Dynamic<T>` and the
		type behind a lazy type. Reflaxe kept one function or structure type
		for each printed form (`Std.string`), and every structure type prints
		the same text, so only the first of each form was read that way. This
		keeps that rule, because a wider rule could add a `require` line.
	**/
	function readPastDynamicOnce(type:Type):Void {
		var printed = Std.string(type);
		if (!readPastDynamic.exists(printed)) {
			readPastDynamic.set(printed, true);
			target.collectType(type);
		}
	}

	/**
		True when `RequireRegistry.collectType` can find a type that `addType`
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
