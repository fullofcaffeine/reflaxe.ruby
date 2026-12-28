package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.naming.RubyNaming;
import sys.FileSystem;

/**
	Decides whether pure Ruby output can leave out the reflection metadata of
	its classes.

	Every generated class answers `__hx_name` (its Haxe name) and
	`__hx_fields` (its Haxe field names), and some also answer
	`__hx_ruby_names` (members whose Ruby name is not the default one). Only
	the hxruby runtime reads them:

	- `stringify`, behind `Std.string`, `trace`, `Sys.println`, String `+`
	  and `Array.join`, prints the Haxe class name of an object without
	  `toString`, and the Haxe name of a class value. HxValueException, the
	  carrier of a thrown value that is not an exception, takes its message
	  from `stringify`.
	- The `reflect_*` helpers, behind `Reflect`, a field of a `Dynamic` value
	  and a field of an anonymous structure, need `__hx_name` to tell a Haxe
	  object from a Ruby object, and `__hx_ruby_names` to find the Ruby name of
	  a Haxe field.
	- The `type_*` helpers behind `Type` and `json_prepare` behind
	  `haxe.Json.stringify` read the class name and the field lists.

	`-D reflaxe_ruby_prune_reflection_metadata` drops the metadata of every
	class when no code that can run reaches one of these uses with a value
	that can be a class instance. The decision is for the whole program, made
	before any type is compiled, and it keeps the metadata whenever it cannot
	prove that nothing reads it. A rule per class would not be sound: a value
	of any class reaches `Std.string` through `Dynamic`, a type parameter or a
	structure.

	The code that can run is found from these roots: every field of a type
	declared outside the Haxe standard library and this library's `std`
	directory (Ruby code may call any of them), every static initializer, and
	each std field with `@:native`. A field reference adds the field. An
	instance call adds the method that runs for it in each class that is
	created somewhere (`new`) and has the static class or interface of the
	receiver as an ancestor; a call through a structure type, and the
	`iterator`/`hasNext`/`next` calls of a loop, add the method of that name
	in every created class. Library code that the program never calls, such
	as the `Type` class that every build writes, does not count.

	Reachable code needs the metadata when it contains one of these:

	- `Type.createInstance` or `Type.createEmptyInstance`, which can run any
	  constructor. Other `Type` and `Reflect` functions count through their
	  bodies, which name the hxruby helper that the compiler also emits for a
	  direct call: `Type.getClassName` and `Reflect.field` read the metadata,
	  `Type.enumIndex` and `Reflect.compare` do not;
	- a call of a `Dynamic` function value, or `Reflect.callMethod`: only a
	  Haxe method gets null for an argument that the call leaves out;
	- a field read of a `Dynamic` value, or of a structure type whose required
	  fields some created class has (only an object of such a class can be the
	  value; any other value is a Ruby Hash);
	- `Std.string`, `Sys.println`, `Sys.print`, `trace`, String `+` or
	  `Array.join`/`toString` on a value that can be or contain a class
	  instance: anything but `String`, `Int`, `Float`, `Bool`, functions, and
	  arrays, enums and literal structures of those;
	- `throw` of such a value that is not a `haxe.Exception`;
	- raw Ruby code (`untyped __ruby__`, `@:native`) that names a metadata
	  method, HxValueException, or an hxruby helper that is not in
	  `METADATA_FREE_HELPERS`.

	`scripts/ci/runtime-usage-check.js` pins the places where the compiler
	emits a helper that reads the metadata, so a new lowering cannot bypass
	this list.

	Static types are trusted as the compiler trusts them elsewhere (see
	`RubyDynamicValueSemantics`): a local initialized from a `Dynamic` value
	counts as `Dynamic`, but a `Dynamic` value passed to an `Int` parameter is
	taken to be an `Int`. Ruby code that calls `HXRuby` reflection or the std
	classes (`Std`, `Type`) on generated objects is outside the analysis.

	This is opt-in for 1.x: without the metadata, Ruby code can no longer ask
	a generated class for `__hx_name` or `__hx_fields`. Rails output always
	keeps the metadata. The default (no define) keeps it on every class.
**/
class RubyReflectionReach {
	public static inline final DEFINE = "reflaxe_ruby_prune_reflection_metadata";

	/**
		The hxruby helpers that raw Ruby code may name without needing the
		metadata. They never read `__hx_name`, `__hx_fields` or
		`__hx_ruby_names`, directly or through another helper;
		`scripts/ci/runtime-usage-check.js` checks that against
		`runtime/hxruby/core.rb`. Any other helper keeps the metadata.
	**/
	public static final METADATA_FREE_HELPERS = [
		"checked_cast",
		"enum_eq",
		"enum_index",
		"enum_parameters",
		"enum_tag",
		"int_key",
		"is_of_type",
		"iterator",
		"json_reject_lax_syntax",
		"json_replace_lone_surrogates",
		"key_value_iterator",
		"math_binary",
		"math_fceil",
		"math_ffloor",
		"math_fround",
		"math_max",
		"math_min",
		"math_pow",
		"math_round",
		"math_unary",
		"native_iterator",
		"parse_float",
		"parse_int",
		"reflect_compare",
		"reflect_compare_methods",
		"reflect_is_enum_value",
		"reflect_is_function",
		"reflect_is_object",
		"reflect_make_var_args",
		"regexp_source",
		"stack_frames",
		"type_all_enums",
		"type_create_enum",
		"type_create_enum_index",
		"type_enum_constructs",
		"type_get_class",
		"type_get_enum",
		"type_get_super_class",
		"typeof"
	];

	/**
		The hxruby helpers that find a type by its Haxe name. They read
		`__hx_name` only to find a class whose Ruby constant has another
		spelling (`_Dog.Animal`, `Queue_`), so they keep the metadata only in a
		build with such a class (`hasRenamedClass`).
	**/
	static final NAME_LOOKUP_HELPERS = ["type_resolve_class", "type_resolve_enum"];

	/** True when this build has a class of its own whose Ruby constant is not the Haxe path with capitals. **/
	static var hasRenamedClass:Bool = false;

	/** The Haxe core types whose values print without a class name. **/
	static final BASIC_TYPES = ["Int", "Float", "Bool", "Void"];

	/** The calls that a `for` loop or an hxruby iterator makes on an object without a typed call in the tree. **/
	static final ITERATION_METHODS = ["iterator", "keyValueIterator", "hasNext", "next"];

	static var keep:Bool = true;

	/** Decides for this build; called once per build, before any type is compiled. **/
	public static function analyze(moduleTypes:Array<ModuleType>, railsMode:Bool):Void {
		keep = railsMode || !Context.defined(DEFINE) || new RubyReflectionReach(moduleTypes).reachesMetadata();
	}

	/** False only when the define is on and no reachable code can read the class metadata. **/
	public static function keepsClassMetadata():Bool {
		return keep;
	}

	final classes:Array<ClassType> = [];
	final reached:Map<String, Bool> = [];
	final pending:Array<TypedExpr> = [];
	final created:Array<ClassType> = [];
	final createdKeys:Map<String, Bool> = [];
	final calls:Array<{owner:Null<String>, name:String}> = [];
	final callKeys:Map<String, Bool> = [];
	final ancestorKeys:Map<String, Map<String, Bool>> = [];
	final dynamicLocals:Map<Int, Bool> = [];
	final enumsInProgress:Map<String, Bool> = [];
	final structureReads:Array<Array<String>> = [];
	final stdDirectories:Array<String>;
	var found:Bool = false;

	function new(moduleTypes:Array<ModuleType>) {
		stdDirectories = [
			for (anchor in ["StdTypes.hx", "reflaxe/ruby/RubyCompiler.hx"]) {
				var directory = Path.directory(Context.resolvePath(anchor));
				fullPath(anchor == "StdTypes.hx" ? directory : Path.join([directory, "..", "..", "..", "std"]));
			}
		];
		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(ref) if (!ref.get().isExtern):
					classes.push(ref.get());
				case _:
			}
		}
		hasRenamedClass = Lambda.exists(classes, type -> !type.kind.match(KAbstractImpl(_)) && !isStdDeclaration(type) && isRenamed(type));
	}

	static function isRenamed(type:ClassType):Bool {
		return Lambda.exists(type.pack.concat([type.name]),
			part -> part.charAt(0) == "_" || RubyNaming.toConstantName(part) != part.charAt(0).toUpperCase() + part.substr(1));
	}

	function reachesMetadata():Bool {
		for (classType in classes) {
			addRoots(classType);
		}
		while (!found && pending.length > 0) {
			visit(pending.pop());
		}
		return found;
	}

	function addRoots(classType:ClassType):Void {
		if (classType.init != null) {
			pending.push(classType.init);
		}
		var owned = !isStdDeclaration(classType);
		if (owned) {
			create(classType);
			reachConstructors(classType);
		}
		for (field in classType.statics.get()) {
			if (owned || field.kind.match(FVar(_, _)) || field.meta.has(":native")) {
				reachField(classType, field, true);
			}
		}
		for (field in classType.fields.get()) {
			if (owned || field.meta.has(":native")) {
				reachField(classType, field, false);
			}
		}
	}

	function visit(expr:Null<TypedExpr>):Void {
		if (found || expr == null) {
			return;
		}
		for (parameter in RubyDynamicValueSemantics.untypedParameters(expr)) {
			dynamicLocals.set(parameter.id, true);
		}
		switch (expr.expr) {
			case TConst(TString(code)) if (namesMetadataRuntime(code)):
				found = true;
			case TVar(variable, init) if (init != null && ((isDynamic(init.t) && !isDynamic(variable.t)) || readsDynamicLocal(init))):
				// The typer may give such a local a narrow type (`Int`, a structure)
				// although it holds whatever the Dynamic value was.
				dynamicLocals.set(variable.id, true);
			case TCall({expr: TField(_, FStatic(owner, field))}, args) if (stringifiesArguments(owner.get(), field.toString())):
				// The compiler lowers these calls in place, or (trace) runs a
				// body that only converts the arguments to text.
				for (arg in args) {
					if (!classFreeExpr(arg)) {
						found = true;
					}
				}
				visitAll(args);
				return;
			case TCall({expr: TField(_, FStatic(owner, field))}, args) if (wrapsThrownValue(owner.get(), field.toString())):
				if (args.length > 0 && !throwsSafely(args[0])) {
					found = true;
				}
				visitAll(args);
				return;
			case TCall({expr: TField(target, access)}, []) if (!access.match(FStatic(_, _)) && fieldName(access) == "iterator"):
				// The compiler emits `HXRuby.iterator(target)`, which calls the
				// object's `iterator` and wraps anything else.
				callEverywhere(null, "iterator");
				visit(target);
				return;
			case TCall({expr: TField(target, FAnon(field))}, args)
				if (!isDynamic(target.t) && field.get().kind.match(FMethod(_)) && !readsCoreMember(target, field.toString())):
				// A method of a structure type is a direct Ruby call on the value:
				// it runs the method of that name on whichever object is there. A
				// structure that can hold a String or an Array reads the method
				// through `HXRuby.reflect_field` (RubyReflectiveFieldSemantics), so
				// such a call is a field read and takes the `TField` case below.
				callEverywhere(null, field.toString());
				visit(target);
				visitAll(args);
				return;
			case TCall(callee, _) if (!callee.expr.match(TConst(TSuper) | TIdent(_)) && RubyFunctionCalls.isUntyped(callee)):
				// `HXRuby.callable` asks whether a bound method is a Haxe method.
				found = true;
			case TField(target, access):
				fieldAccess(target, access);
				if (!target.expr.match(TTypeExpr(_))) {
					visit(target);
				}
				return;
			case TNew(classRef, _, args):
				var classType = RubyTypeSnapshots.classOf(classRef);
				if (classType.isExtern && namesMetadataRuntimeIn(classType.meta)) {
					found = true;
				}
				create(classType);
				reachConstructors(classType);
			case TTypeExpr(TClassDecl(classRef)):
				// A class value can be instantiated where the tree does not show it.
				create(RubyTypeSnapshots.classOf(classRef));
				reachConstructors(RubyTypeSnapshots.classOf(classRef));
			case TBinop(OpAdd | OpAssignOp(OpAdd), left, right) if (!classFreeExpr(left) || !classFreeExpr(right)):
				found = true;
			case TThrow(value) if (!throwsSafely(value)):
				found = true;
			case TFor(_, _, _):
				for (name in ITERATION_METHODS) {
					callEverywhere(null, name);
				}
			case _:
		}
		TypedExprTools.iter(expr, visit);
	}

	function visitAll(exprs:Array<TypedExpr>):Void {
		for (expr in exprs) {
			visit(expr);
		}
	}

	function fieldAccess(target:TypedExpr, access:FieldAccess):Void {
		switch (access) {
			case FStatic(ownerRef, fieldRef):
				var owner = ownerRef.get();
				var field = fieldRef.get();
				if (runsAnyConstructor(owner, field.name)
					|| (owner.isExtern && (namesMetadataRuntimeIn(owner.meta) || namesMetadataRuntimeIn(field.meta)))) {
					found = true;
					return;
				}
				reachField(owner, field, true);
			case FInstance(ownerRef, _, fieldRef):
				instanceAccess(target, ownerRef.get(), fieldRef.get());
			case FClosure(owner, fieldRef):
				if (owner == null) {
					if (isDynamic(target.t)) {
						found = true;
					} else if (readsCoreMember(target, fieldRef.toString())
						|| RubyFunctionCalls.fitsLiteral(target.t, fieldRef.toString())) {
						structureRead(target);
					}
					callEverywhere(null, fieldRef.toString());
				} else {
					instanceAccess(target, RubyTypeSnapshots.classOf(owner.c), fieldRef.get());
				}
			case FAnon(_):
				structureRead(target);
			case FDynamic(_):
				found = true;
			case FEnum(_, _):
		}
	}

	/**
		A field of a structure read through `HXRuby.value_field` or one of its
		relatives (RubyReflectiveFieldSemantics.reader), which read the metadata
		of an object. Only an object of a created class that has the
		required fields can be the value; any other value is a Hash, a String, or
		an Array.
	**/
	function structureRead(target:TypedExpr):Void {
		var required = isDynamic(target.t) ? null : requiredFields(target.t);
		if (required == null || Lambda.exists(created, classType -> hasInstanceFields(classType, required))) {
			found = true;
		} else {
			structureReads.push(required);
		}
	}

	/**
		A member of a structure that the compiler reads through
		`HXRuby.reflect_field` because a String or an Array can be the value. The
		compiler keeps `keyValueIterator` on `HXRuby.key_value_iterator`, which
		calls the method of an object as a direct call does.
	**/
	static function readsCoreMember(target:TypedExpr, name:String):Bool {
		return name != "keyValueIterator" && RubyReflectiveFieldSemantics.holdsCoreValue(target.t);
	}

	function instanceAccess(target:TypedExpr, owner:ClassType, field:ClassField):Void {
		if (isCoreType(owner, "Array") && (field.name == "join" || field.name == "toString")) {
			if (!classFree(arrayElementType(target.t))) {
				found = true;
			}
			return;
		}
		if (owner.isExtern && namesMetadataRuntimeIn(field.meta)) {
			found = true;
			return;
		}
		if (target.expr.match(TConst(TSuper))) {
			// `super.name()` runs the inherited body, not the override.
			reachField(owner, field, false);
			return;
		}
		callEverywhere(classKey(owner), field.name);
	}

	/** Reaches `name` on every created class that has `owner` (any class when null) as an ancestor. **/
	function callEverywhere(owner:Null<String>, name:String):Void {
		var key = (owner ?? "*") + "#" + name;
		if (callKeys.exists(key)) {
			return;
		}
		callKeys.set(key, true);
		calls.push({owner: owner, name: name});
		for (classType in created) {
			if (owner == null || ancestors(classType).exists(owner)) {
				reachInherited(classType, name);
			}
		}
	}

	function create(classType:ClassType):Void {
		if (classType.isExtern || classType.isInterface) {
			return;
		}
		var key = classKey(classType);
		if (createdKeys.exists(key)) {
			return;
		}
		createdKeys.set(key, true);
		created.push(classType);
		if (Lambda.exists(structureReads, required -> hasInstanceFields(classType, required))) {
			found = true;
		}
		var classAncestors = ancestors(classType);
		for (call in calls) {
			if (call.owner == null || classAncestors.exists(call.owner)) {
				reachInherited(classType, call.name);
			}
		}
	}

	/** Reaches the instance field `name` that an object of `classType` runs: its own or the nearest inherited one. **/
	function reachInherited(classType:ClassType, name:String):Void {
		var cursor:Null<ClassType> = classType;
		while (cursor != null) {
			for (field in cursor.fields.get()) {
				if (field.name == name) {
					reachField(cursor, field, false);
					return;
				}
			}
			cursor = superClassOf(cursor);
		}
	}

	/** `new C(...)` runs the constructor of C and of each superclass, with their instance variable initializers. **/
	function reachConstructors(classType:ClassType):Void {
		var cursor:Null<ClassType> = classType;
		while (cursor != null) {
			var key = classKey(cursor) + "#new";
			if (!reached.exists(key)) {
				reached.set(key, true);
				if (cursor.constructor != null) {
					pending.push(cursor.constructor.get().expr());
				}
				for (field in cursor.fields.get()) {
					if (field.kind.match(FVar(_, _))) {
						pending.push(field.expr());
					}
				}
			}
			cursor = superClassOf(cursor);
		}
	}

	function reachField(owner:ClassType, field:ClassField, isStatic:Bool):Void {
		var key = classKey(owner) + (isStatic ? "." : "#") + field.name;
		if (reached.exists(key)) {
			return;
		}
		reached.set(key, true);
		pending.push(field.expr());
	}

	function ancestors(classType:ClassType):Map<String, Bool> {
		var key = classKey(classType);
		var known = ancestorKeys.get(key);
		if (known != null) {
			return known;
		}
		var keys:Map<String, Bool> = [key => true];
		ancestorKeys.set(key, keys);
		var parent = superClassOf(classType);
		if (parent != null) {
			for (ancestor in ancestors(parent).keys()) {
				keys.set(ancestor, true);
			}
		}
		for (implemented in classType.interfaces) {
			for (ancestor in ancestors(RubyTypeSnapshots.classOf(implemented.t)).keys()) {
				keys.set(ancestor, true);
			}
		}
		return keys;
	}

	/** A thrown `haxe.Exception` is raised as it is; any other value goes into an HxValueException, whose message is its text. **/
	function throwsSafely(value:TypedExpr):Bool {
		return switch (TypeTools.follow(value.t)) {
			case TInst(classRef, _) if (RubyExceptionLowering.isHaxeExceptionClass(RubyTypeSnapshots.classOf(classRef))): true;
			case _: classFreeExpr(value);
		}
	}

	/**
		True when the value cannot be, or contain, an object of a generated
		class, so converting it to text does not read a class name. A literal
		structure or array is judged by its entries; a read rooted in a local
		initialized from `Dynamic` can hold anything.
	**/
	function classFreeExpr(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TConst(TInt(_) | TFloat(_) | TString(_) | TBool(_) | TNull): true;
			case TParenthesis(inner) | TMeta(_, inner): classFreeExpr(inner);
			case TObjectDecl(fields): Lambda.foreach(fields, field -> classFreeExpr(field.expr) && textFunctionClassFree(field));
			case TArrayDecl(values): Lambda.foreach(values, classFreeExpr);
			// An unchecked cast keeps the value; a checked cast lets through only a value of its type.
			case TCast(inner, null): classFreeExpr(inner);
			case TCast(inner, _): classFreeExpr(inner) || classFree(expr.t);
			case _ if (readsDynamicLocal(expr)): false;
			case _: classFree(expr.t);
		}
	}

	/** A structure's `toString` function supplies its text, so its result is converted too. **/
	function textFunctionClassFree(field:{name:String, expr:TypedExpr}):Bool {
		if (field.name != "toString") {
			return true;
		}
		return switch (TypeTools.follow(field.expr.t)) {
			case TFun(_, result): classFree(result);
			case _: true;
		}
	}

	function readsDynamicLocal(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TLocal(variable): dynamicLocals.exists(variable.id);
			case TField(target, FAnon(_) | FDynamic(_)) | TArray(target, _): readsDynamicLocal(target);
			case TParenthesis(inner) | TMeta(_, inner): readsDynamicLocal(inner);
			case _: false;
		}
	}

	function classFree(type:Null<Type>):Bool {
		if (type == null) {
			return false;
		}
		return switch (TypeTools.followWithAbstracts(type)) {
			case TInst(classRef, [element]) if (isCoreType(RubyTypeSnapshots.classOf(classRef), "Array")):
				classFree(element);
			case TInst(classRef, _):
				isCoreType(RubyTypeSnapshots.classOf(classRef), "String");
			case TAbstract(abstractRef, _): abstractRef.get().pack.length == 0 && BASIC_TYPES.indexOf(abstractRef.get().name) != -1;
			case TFun(_, _): true;
			case TEnum(enumRef, params): enumClassFree(enumRef.get(), params, type);
			case _: false;
		}
	}

	/** An enum value prints its constructor arguments. A recursive enum is class-free when its other arguments are. **/
	function enumClassFree(enumType:EnumType, params:Array<Type>, type:Type):Bool {
		var key = TypeTools.toString(type);
		if (enumsInProgress.exists(key)) {
			return true;
		}
		enumsInProgress.set(key, true);
		var result = true;
		for (construct in enumType.constructs) {
			switch (construct.type) {
				case TFun(args, _):
					for (arg in args) {
						result = result && classFree(TypeTools.applyTypeParameters(arg.t, enumType.params, params));
					}
				case _:
			}
		}
		enumsInProgress.remove(key);
		return result;
	}

	/**
		The required fields of a structure type, or null when the type is not a
		plain structure. A field read of a structure is `HXRuby.value_field`
		(or a Hash index, see RubyStructureFieldAccess), which needs the
		metadata when the value is an object; it can be one only if a created
		class has every required field.
	**/
	static function requiredFields(type:Type):Null<Array<String>> {
		return switch (TypeTools.follow(type)) {
			case TAnonymous(anonRef) if (anonRef.get().status.match(AClosed | AOpened | AConst | AExtend(_))):
				[for (field in anonRef.get().fields) if (!field.meta.has(":optional")) field.name];
			case _: null;
		}
	}

	function hasInstanceFields(classType:ClassType, names:Array<String>):Bool {
		return Lambda.foreach(names, name -> hasInstanceField(classType, name));
	}

	function hasInstanceField(classType:ClassType, name:String):Bool {
		var cursor:Null<ClassType> = classType;
		while (cursor != null) {
			for (field in cursor.fields.get()) {
				if (field.name == name) {
					return true;
				}
			}
			cursor = superClassOf(cursor);
		}
		return false;
	}

	/** A type declared in a file below the Haxe std directory or this library's `std` directory. A file that cannot be found is the program's. **/
	function isStdDeclaration(classType:ClassType):Bool {
		var file = fullPath(Context.getPosInfos(classType.pos).file);
		if (file == null) {
			return false;
		}
		for (directory in stdDirectories) {
			if (directory != null && StringTools.startsWith(file, Path.addTrailingSlash(directory))) {
				return true;
			}
		}
		return false;
	}

	static function fullPath(path:String):Null<String> {
		return path != null && FileSystem.exists(path) ? Path.normalize(FileSystem.fullPath(path)) : null;
	}

	static function arrayElementType(type:Type):Null<Type> {
		return switch (TypeTools.follow(type)) {
			case TInst(_, [element]): element;
			case _: null;
		}
	}

	static function stringifiesArguments(owner:ClassType, name:String):Bool {
		return switch (owner.pack.concat([owner.name]).join(".")) {
			case "Std": name == "string";
			case "Sys": name == "println" || name == "print";
			case "haxe.Log": name == "trace";
			case _: false;
		}
	}

	/** `haxe.Exception.thrown`/`caught` put a value that is not an exception into an HxValueException. **/
	static function wrapsThrownValue(owner:ClassType, name:String):Bool {
		return owner.isExtern && owner.pack.concat([owner.name]).join(".") == "haxe.Exception" && (name == "thrown" || name == "caught");
	}

	/**
		`Type.createInstance` and `Type.createEmptyInstance` build an object of
		a class that the tree does not name, so any method can run after them.
		The other `Type` and `Reflect` functions are judged by their bodies (or
		by the helper that the compiler emits in their place, which is the
		same one): `Type.getClassName` and `Reflect.field` name helpers that
		read the metadata, `Type.enumIndex` and `Reflect.compare` do not.
	**/
	static function runsAnyConstructor(owner:ClassType, name:String):Bool {
		return owner.pack.length == 0 && owner.name == "Type" && (name == "createInstance" || name == "createEmptyInstance");
	}

	static function fieldName(access:FieldAccess):String {
		return switch (access) {
			case FInstance(_, _, field) | FStatic(_, field) | FAnon(field) | FClosure(_, field): field.toString();
			case FEnum(_, field): field.name;
			case FDynamic(name): name;
		}
	}

	static function isCoreType(classType:ClassType, name:String):Bool {
		return classType.pack.length == 0 && classType.name == name;
	}

	static function isDynamic(type:Null<Type>):Bool {
		return RubyDynamicValueSemantics.isDynamicType(type);
	}

	static function superClassOf(classType:ClassType):Null<ClassType> {
		return classType.superClass == null ? null : RubyTypeSnapshots.classOf(classType.superClass.t);
	}

	static function classKey(classType:ClassType):String {
		return classType.module + ":" + classType.name;
	}

	static function namesMetadataRuntimeIn(meta:MetaAccess):Bool {
		for (entry in meta.extract(":native")) {
			for (param in entry.params) {
				switch (param.expr) {
					case EConst(CString(code, _)) if (namesMetadataRuntime(code)):
						return true;
					case _:
				}
			}
		}
		return false;
	}

	/** True when raw Ruby code names a metadata method, the value-exception carrier, or an hxruby helper that may read the metadata. **/
	static function namesMetadataRuntime(code:String):Bool {
		for (needle in [
			"__hx_name",
			"__hx_fields",
			"__hx_ruby_names",
			"HxValueException",
			"HxException.wrap",
			"HxException.thrown",
			"HxException.caught"
		]) {
			if (code.indexOf(needle) != -1) {
				return true;
			}
		}
		var helper = ~/HXRuby\s*\.\s*([A-Za-z0-9_]+[?!]?)/;
		var rest = code;
		while (helper.match(rest)) {
			var name = helper.matched(1);
			if (NAME_LOOKUP_HELPERS.contains(name) ? hasRenamedClass : METADATA_FREE_HELPERS.indexOf(name) == -1) {
				return true;
			}
			rest = helper.matchedRight();
		}
		return false;
	}
}
#end
