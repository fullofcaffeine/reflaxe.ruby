package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Type;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyStringLiteral;
import reflaxe.ruby.compiler.RubyPlaceLowering.RubyPlace;
import sys.FileSystem;

/**
	Decides how a field of an anonymous structure is read and written.

	By default every structure field goes through a read helper of hxruby
	(`HXRuby.value_field` for most, see RubyReflectiveFieldSemantics.reader) and
	`HXRuby.set_field`. The read helpers also find a Symbol key, so Ruby code
	can pass `{title: "x"}` to a generated method that takes a structure, and
	they return `nil` for a field of `nil`. That is the 1.x contract.

	`-D reflaxe_ruby_string_key_structures` is the user's promise that every
	structure that reaches generated code is either a value this class
	recognizes below or a Hash with the String keys of a Haxe object literal.
	With it, the structures that can only be such a Hash are indexed directly.

	A Haxe object literal is a Ruby Hash whose String keys are the Haxe field
	names (`{"title" => title}`). A value whose static type is a structure is
	not always such a Hash: Haxe also accepts, where a structure is expected,

	- an object of any class or interface that has the fields of the
	  structure (the compiler keeps their values in instance variables);
	- a class, enum or abstract used as a value, whose static fields or
	  constructors are the fields;
	- an object that the hxruby runtime makes: its `NativeIterator` and
	  `ArrayKeyValueIterator` for an `Iterator`, and its `KeyValueEntry` for
	  the entry of a key-value loop;
	- a value that Ruby code makes and that a Haxe declaration describes: an
	  extern member, or a member of the Haxe or RubyHx standard library, which
	  the compiler may lower to a Ruby call or to raw Ruby. Such a Hash can
	  have Symbol keys.

	The hxruby field helpers read and write each of these. They are needed only when one of them can be the value. With the define,
	this class finds the structures that none of them can be, and indexes
	those directly:
	`draft["title"]` and `draft["title"] = value`. For a Hash with String keys
	the index gives the same value as the helper, `nil` for an absent optional
	field included. On `nil` the index raises NoMethodError, as Haxe raises for
	a field of null; the read helper returned `nil` there.

	With the define, a structure is indexed when the receiver is not
	`Dynamic` and is not a local initialized from a `Dynamic` value (see
	RubyDynamicValueSemantics), the structure has at least one required
	field, and no shape from the list above has every required field. Each class, enum, abstract, runtime object
	and structure named in an extern or standard library signature is one
	shape: its set of field names. Field types are not compared, which only
	keeps more reads reflective.

	The decision is for the whole program: the shapes come from every type of
	the build, so a structure is reflective in every module as soon as one
	class anywhere has its fields.

	The define makes static types trusted here as the compiler trusts them
	elsewhere: a `Dynamic` value that reaches a structure-typed parameter,
	field or return value, an unchecked `cast`, and a structure that Ruby code
	passes to a generated method must use the Hash form of an object literal.
	A Hash with Symbol keys then reads as if its fields were absent.
**/
class RubyStructureFieldAccess {
	public static inline final DEFINE = "reflaxe_ruby_string_key_structures";

	/**
		The objects that the hxruby runtime gives to Haxe code for a structure
		type: its `NativeIterator` and `ArrayKeyValueIterator` (an `Iterator`)
		and its `KeyValueEntry` (the entry of an Array key-value loop), all in
		`runtime/hxruby/core.rb`.
		The standard library names these structures too; this list keeps the
		rule when those modules are not typed.
	**/
	static final RUNTIME_SHAPES = [["hasNext", "next"], ["key", "value"]];

	static var enabled:Bool = false;
	static var moduleTypes:Array<ModuleType> = [];

	/** Each shape, filed under each of its field names. Built on the first question. **/
	static var shapesByField:Null<Map<String, Array<Map<String, Bool>>>> = null;

	/** The answer for each set of required field names, by its sorted names. **/
	static var verdicts:Map<String, Bool> = [];

	static var stdDirectories:Array<String> = [];
	static var stdFiles:Map<String, Bool> = [];

	/** Takes the types of this build and drops the facts of the previous one; called once per build. **/
	public static function useTypes(types:Array<ModuleType>):Void {
		enabled = Context.defined(DEFINE);
		moduleTypes = types;
		shapesByField = null;
		verdicts = [];
		stdFiles = [];
	}

	/**
		The storage place of `target.field`: with the define, a Hash index when
		the structure can only be an object literal; else the reflective place
		that the hxruby field helpers read and write. `type` is the static type
		of the field in this expression, with type parameters applied.
	**/
	public static function place(target:TypedExpr, access:FieldAccess, receiver:RubyExpr, type:Type):RubyPlace {
		var name = RubyMetadataLiterals.fieldAccessRawName(access);
		return indexesHash(target, access) ? HashPlace(receiver, name) : ReflectivePlace(receiver, name, RubyReflectiveFieldSemantics.reader(access, type));
	}

	/**
		The Ruby text after the receiver of a field read in an ERB tag:
		`["title"]` for a structure that `place` indexes, else the method call
		`.title`. A view can receive a model or another Ruby object through a
		structure type, and only a method call reads its field.
	**/
	public static function templateRead(target:TypedExpr, access:FieldAccess, method:String):String {
		return indexesHash(target, access) ? "[" + RubyStringLiteral.quote(RubyMetadataLiterals.fieldAccessRawName(access)) + "]" : "." + method;
	}

	/** True when `target.field` can only be a String key of a Hash. Always false without the define. **/
	public static function indexesHash(target:TypedExpr, access:FieldAccess):Bool {
		if (!enabled || !access.match(FAnon(_)) || RubyDynamicValueSemantics.isDynamic(target)) {
			return false;
		}
		var required = requiredFields(target.t);
		if (required == null || required.length == 0) {
			return false;
		}
		required.sort((left, right) -> left < right ? -1 : (left > right ? 1 : 0));
		var key = required.join(",");
		var verdict = verdicts.get(key);
		if (verdict == null) {
			verdict = !hasShapeWith(required);
			verdicts.set(key, verdict);
		}
		return verdict;
	}

	/**
		The required field names of a plain structure type, or null for any
		other type. The statics of a class, enum or abstract are a structure
		type too, but such a value is the Ruby class or module.
	**/
	static function requiredFields(type:Type):Null<Array<String>> {
		return switch (Context.follow(type)) {
			case TAnonymous(anonRef):
				var anon = anonRef.get();
				anon.status.match(AClosed | AOpened | AConst | AExtend(_)) ? [for (field in anon.fields) if (!field.meta.has(":optional")) field.name] : null;
			case _: null;
		}
	}

	static function hasShapeWith(required:Array<String>):Bool {
		var byField = shapesByField == null ? (shapesByField = collectShapes()) : shapesByField;
		var candidates:Null<Array<Map<String, Bool>>> = null;
		for (name in required) {
			var filed = byField.get(name);
			if (filed == null) {
				return false;
			}
			if (candidates == null || filed.length < candidates.length) {
				candidates = filed;
			}
		}
		for (shape in candidates) {
			if (Lambda.foreach(required, name -> shape.exists(name))) {
				return true;
			}
		}
		return false;
	}

	static function collectShapes():Map<String, Array<Map<String, Bool>>> {
		var collector = new ShapeCollector(isStdPosition);
		for (shape in RUNTIME_SHAPES) {
			collector.add(shape);
		}
		stdDirectories = [
			for (anchor in ["StdTypes.hx", "reflaxe/ruby/RubyCompiler.hx"]) {
				var directory = Path.directory(Context.resolvePath(anchor));
				fullPath(anchor == "StdTypes.hx" ? directory : Path.join([directory, "..", "..", "..", "std"]));
			}
		];
		for (moduleType in moduleTypes) {
			collector.addModuleType(moduleType);
		}
		return collector.byField;
	}

	/** A declaration in a file below the Haxe std directory or this library's `std` directory. **/
	static function isStdPosition(pos:haxe.macro.Expr.Position):Bool {
		var file = Context.getPosInfos(pos).file;
		var known = stdFiles.get(file);
		if (known != null) {
			return known;
		}
		var resolved = fullPath(file);
		var result = resolved != null
			&& Lambda.exists(stdDirectories, directory -> directory != null
				&& StringTools.startsWith(resolved, Path.addTrailingSlash(directory)));
		stdFiles.set(file, result);
		return result;
	}

	static function fullPath(path:String):Null<String> {
		return path != null && FileSystem.exists(path) ? Path.normalize(FileSystem.fullPath(path)) : null;
	}
}

/**
	Gathers the field-name sets that a structure-typed value can have when it
	is not an object literal (see RubyStructureFieldAccess).
**/
private class ShapeCollector {
	public final byField:Map<String, Array<Map<String, Bool>>> = [];

	final isStd:haxe.macro.Expr.Position->Bool;
	final seenTypes:Map<String, Bool> = [];

	public function new(isStd:haxe.macro.Expr.Position->Bool) {
		this.isStd = isStd;
	}

	public function add(names:Array<String>):Void {
		if (names.length == 0) {
			return;
		}
		var shape:Map<String, Bool> = [for (name in names) name => true];
		for (name in shape.keys()) {
			var filed = byField.get(name);
			if (filed == null) {
				byField.set(name, [shape]);
			} else {
				filed.push(shape);
			}
		}
	}

	public function addModuleType(moduleType:ModuleType):Void {
		switch (moduleType) {
			case TClassDecl(classRef):
				var classType = RubyTypeSnapshots.classOf(classRef);
				var names:Array<String> = [];
				instanceFieldNames(classType, names, []);
				add(names);
				var statics = classType.statics.get();
				add([for (field in statics) field.name]);
				var foreign = classType.isExtern || isStd(classType.pos);
				for (field in classType.fields.get().concat(statics)) {
					if (foreign || field.isExtern) {
						addStructuresIn(field.type);
					}
				}
				if (foreign && classType.constructor != null) {
					addStructuresIn(classType.constructor.get().type);
				}
			case TEnumDecl(enumRef):
				var enumType = enumRef.get();
				add(enumType.names);
				if (enumType.isExtern) {
					for (construct in enumType.constructs) {
						addStructuresIn(construct.type);
					}
				}
			case TAbstract(abstractRef):
				addAbstract(abstractRef.get());
			case TTypeDecl(_):
		}
	}

	/**
		An abstract value is its underlying value. A cast-free `from` puts a
		value of another type there, and a cast-free `to` hands the underlying
		value on as another type, so both sides may hold a value that is not
		an object literal.
	**/
	function addAbstract(abstractType:AbstractType):Void {
		if (abstractType.impl != null) {
			var statics = abstractType.impl.get().statics.get();
			add([for (field in statics) field.name]);
			if (abstractType.isExtern || isStd(abstractType.pos)) {
				for (field in statics) {
					addStructuresIn(field.type);
				}
			}
		}
		var castFree = false;
		for (conversion in abstractType.from.concat(abstractType.to)) {
			if (conversion.field == null) {
				castFree = true;
				addStructuresIn(conversion.t);
			}
		}
		if (castFree) {
			addStructuresIn(abstractType.type);
		}
	}

	/** Adds the names of the instance fields of a class with those of its superclasses and interfaces. **/
	function instanceFieldNames(classType:ClassType, names:Array<String>, visited:Map<String, Bool>):Void {
		var key = classType.module + ":" + classType.name;
		if (visited.exists(key)) {
			return;
		}
		visited.set(key, true);
		for (field in classType.fields.get()) {
			names.push(field.name);
		}
		if (classType.superClass != null) {
			instanceFieldNames(RubyTypeSnapshots.classOf(classType.superClass.t), names, visited);
		}
		for (parent in classType.interfaces) {
			instanceFieldNames(RubyTypeSnapshots.classOf(parent.t), names, visited);
		}
	}

	/** Adds every structure that a type names, also inside type parameters, functions, typedefs and the underlying type of an abstract. **/
	function addStructuresIn(type:Null<Type>):Void {
		if (type == null) {
			return;
		}
		switch (type) {
			case TMono(ref):
				addStructuresIn(ref.get());
			case TLazy(lazy):
				addStructuresIn(lazy());
			case TInst(_, params) | TEnum(_, params):
				addAll(params);
			case TType(defRef, params):
				addAll(params);
				var defType = defRef.get();
				if (firstVisit("typedef " + defType.module + "." + defType.name)) {
					addStructuresIn(defType.type);
				}
			case TAbstract(abstractRef, params):
				addAll(params);
				var abstractType = abstractRef.get();
				if (firstVisit("abstract " + abstractType.module + "." + abstractType.name)) {
					addStructuresIn(abstractType.type);
				}
			case TFun(args, ret):
				for (arg in args) {
					addStructuresIn(arg.t);
				}
				addStructuresIn(ret);
			case TAnonymous(anonRef):
				var anon = anonRef.get();
				add([for (field in anon.fields) field.name]);
				for (field in anon.fields) {
					addStructuresIn(field.type);
				}
			case TDynamic(inner):
				if (inner != null) {
					addStructuresIn(inner);
				}
		}
	}

	function addAll(types:Array<Type>):Void {
		for (type in types) {
			addStructuresIn(type);
		}
	}

	function firstVisit(key:String):Bool {
		if (seenTypes.exists(key)) {
			return false;
		}
		seenTypes.set(key, true);
		return true;
	}
}
#end
