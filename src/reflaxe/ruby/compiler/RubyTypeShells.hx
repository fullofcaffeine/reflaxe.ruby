package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.ClassType;
import reflaxe.data.ClassFuncData;
import reflaxe.data.ClassVarData;
import reflaxe.output.DataAndFileInfo;

/**
	Decides which type shells pure Ruby output keeps.

	A Haxe abstract has no Ruby runtime body, but pure Ruby output writes an
	empty module for each one (`module Int`, `module Haxe::Ds::Map`). The
	module exists so that the abstract can be a value: `Std.isOfType(x, Int)`
	passes the constant `Int` and the runtime compares it by identity. Most
	programs never use most abstracts as values, so "hello world" carries 17
	empty modules. Haxe also gives every abstract an implementation class
	(`_Any.Any_Impl_`); when the abstract has no methods that class is a second
	empty constant.

	`-D reflaxe_ruby_prune_type_shells` keeps a shell only when the compiler
	emitted a reference to its constant, and writes no implementation class
	that has no members. The decision is made after every type is compiled:
	`use` is called at the two places that turn an abstract into a Ruby
	constant name, so the kept set is exactly what the generated code names.
	The runtime tolerates a missing shell: before it compares a type token
	with `Int` or `Dynamic`, it checks that the constant is defined.

	This is opt-in for 1.x because the files and constants are visible to
	Ruby code: a handwritten `Int` or `require "int"` stops working when the
	shell is not written. One Haxe lookup changes too: `Type.resolveEnum`
	with the name of an abstract returns the shell module in default output
	(the Haxe interpreter returns null) and null for a pruned shell.

	The default (no define) keeps every shell and every implementation class.
**/
class RubyTypeShells {
	public static inline final DEFINE = "reflaxe_ruby_prune_type_shells";

	static var pruning:Bool = false;
	static var tracking:Bool = false;
	static var used:Map<String, Bool> = [];
	static var shellPaths:Map<String, String> = [];

	/** Forgets the last build and reads the define; called at the start of each build. **/
	public static function reset(railsMode:Bool):Void {
		pruning = !railsMode && Context.defined(DEFINE);
		tracking = pruning || railsMode;
		used = [];
		shellPaths = [];
	}

	/** True when the build writes the shell of every abstract, used or not. **/
	public static function writesAll():Bool {
		return !tracking;
	}

	/** Records that generated code names the constant of abstract `pack.name`. **/
	public static function use(pack:Array<String>, name:String):Void {
		if (tracking) {
			used.set(key(pack, name), true);
		}
	}

	/**
		True when generated code names the constant of abstract `pack.name`. Rails
		mode writes the shell of a std abstract only then: `Std.isOfType(x, Int)`
		needs `Int`, and no other application gets that constant.
	**/
	public static function isUsed(pack:Array<String>, name:String):Bool {
		return used.exists(key(pack, name));
	}

	/** Records the shell file `path` of abstract `pack.name` as a candidate for `dropUnused`. **/
	public static function declare(pack:Array<String>, name:String, path:String):Void {
		if (pruning) {
			shellPaths.set(key(pack, name), path);
		}
	}

	/**
		True for the implementation class of an abstract that would be written
		with no member. Nothing can refer to such a class: every reference to
		an implementation class is a call of one of its static functions.
	**/
	public static function isMemberlessImplementation(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>):Bool {
		if (!pruning || !classType.kind.match(KAbstractImpl(_)) || varFields.length > 0 || RubyClassInit.codeOf(classType) != null) {
			return false;
		}
		for (field in funcFields) {
			if (field.expr != null) {
				return false;
			}
		}
		return true;
	}

	/**
		Returns `files` without the shells that no generated code names, and
		removes their paths from `emittedPaths` so that the loader and the
		typed requires do not name a file that is not written. Call this when
		every type is compiled and before the loader is built.
	**/
	public static function dropUnused<T>(files:Array<DataAndFileInfo<T>>, emittedPaths:Array<Array<String>>):Array<DataAndFileInfo<T>> {
		if (!pruning) {
			return files;
		}
		return files.filter(file -> {
			var id = key(file.baseType.pack, file.baseType.name);
			var path = shellPaths.get(id);
			if (path == null || used.exists(id)) {
				return true;
			}
			for (paths in emittedPaths) {
				paths.remove(path);
			}
			return false;
		});
	}

	static function key(pack:Array<String>, name:String):String {
		return pack == null || pack.length == 0 ? name : pack.join(".") + "." + name;
	}
}
#end
