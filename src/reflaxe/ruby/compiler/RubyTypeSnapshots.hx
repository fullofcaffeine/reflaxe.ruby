package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import reflaxe.helpers.ModuleTypeHelper;

/**
	`Ref.get()` for class and enum declarations, with a memo for the current
	build.

	Why: in the macro interpreter each `Ref.get()` encodes the whole
	declaration again: a class with its metadata and its `__init__` expression,
	an enum with every constructor and its type. The static initialization
	plan, the member names and the callable contracts read a declaration for
	each use, so most of their time went to encoding a few declarations
	hundreds of times (docs/performance.md, Stage Attribution).

	Contract:

	- The memo key is `ModuleTypeHelper.memoKey`. It is null for a type that
	  shares its printed path with another type, and outside Reflaxe's compile
	  window. Such a type is read each time.
	- A snapshot is for reading. Names, metadata, superclasses and fields do
	  not change after typing.
	- `fields.get()` and `statics.get()` of a snapshot give the same array each
	  time. Copy it before you sort it or add to it. On a declaration that comes
	  straight from `Ref.get()`, each of these calls encodes every field of the
	  class again, so prefer a snapshot in a check that runs for each use.
	- `reset` empties the memo at the start of each build, so a compile server
	  never serves a declaration of an earlier compile.
**/
class RubyTypeSnapshots {
	static var classes:Map<String, ClassType> = [];
	static var enums:Map<String, EnumType> = [];

	/** `RubyCompiler.filterTypes` calls this before anything reads a declaration. **/
	public static function reset():Void {
		classes = [];
		enums = [];
	}

	public static function classOf(ref:Ref<ClassType>):ClassType {
		var key = ModuleTypeHelper.memoKey(TClassDecl(ref));
		if (key == null) {
			return ref.get();
		}
		var type = classes.get(key);
		if (type == null) {
			type = ref.get();
			type.fields = once(type.fields);
			type.statics = once(type.statics);
			classes.set(key, type);
		}
		return type;
	}

	public static function enumOf(ref:Ref<EnumType>):EnumType {
		var key = ModuleTypeHelper.memoKey(TEnumDecl(ref));
		if (key == null) {
			return ref.get();
		}
		var type = enums.get(key);
		if (type == null) {
			type = ref.get();
			enums.set(key, type);
		}
		return type;
	}

	/** `ref`, with one conversion of its value for all calls of `get`. **/
	static function once<T>(ref:Ref<T>):Ref<T> {
		var value:Null<T> = null;
		return {
			get: () -> value ?? (value = ref.get()),
			toString: ref.toString
		};
	}
}
#end
