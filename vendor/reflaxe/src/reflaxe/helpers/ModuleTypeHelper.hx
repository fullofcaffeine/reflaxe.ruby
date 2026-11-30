// =======================================================
// * ModuleTypeHelper
// =======================================================

package reflaxe.helpers;

#if (macro || reflaxe_runtime)

import haxe.macro.Expr;
import haxe.macro.Type;

using reflaxe.helpers.BaseTypeHelper;
using reflaxe.helpers.NameMetaHelper;

/**
	Class for extracting common data shared between the
	`ModuleType` declaration classes.
**/
class ModuleTypeHelper {
	/**
		Per-build memo for `getCommonData`.

		In the eval macro interpreter every `Ref.get()` re-encodes the whole
		declaration (all fields, metadata, and parameters), while
		`Ref.toString()` only prints the type path. Target compilers call
		`getCommonData` tens of thousands of times for a few hundred distinct
		types, so the repeated encoding dominated class compilation.

		The memo is `null` outside `ReflectCompiler.useCompiler`. That keeps
		build macros and other typing-phase callers on the uncached path, where
		a declaration can still change, and it stops a `haxe --wait` server
		from serving a snapshot that belongs to an earlier build.

		The key is the declaration kind plus `Ref.toString()`. Module-level
		type paths are unique. Type-parameter classes that share a path share
		an entry; they also share every `BaseType` value except `pos`.
	**/
	static var commonDataCache: Null<Map<String, BaseType>> = null;

	/**
		Starts a new, empty memo. `ReflectCompiler.useCompiler` calls this
		before it reads any type, so each build starts without old entries.
	**/
	public static function beginCommonDataCache(): Void {
		commonDataCache = [];
	}

	/**
		Drops the memo and returns `getCommonData` to the uncached path.
	**/
	public static function endCommonDataCache(): Void {
		commonDataCache = null;
	}

	public static function getCommonData(type: ModuleType): BaseType {
		final cache = commonDataCache;
		if(cache == null) {
			return readCommonData(type);
		}

		final key = switch(type) {
			case TClassDecl(c): "C" + c.toString();
			case TEnumDecl(e): "E" + e.toString();
			case TTypeDecl(t): "T" + t.toString();
			case TAbstract(a): "A" + a.toString();
		}
		final cached = cache.get(key);
		if(cached != null) {
			return cached;
		}

		final data = readCommonData(type);
		cache.set(key, data);
		return data;
	}

	static function readCommonData(type: ModuleType): BaseType {
		return switch(type) {
			case TClassDecl(c): c.get();
			case TEnumDecl(e): e.get();
			case TTypeDecl(t): t.get();
			case TAbstract(a): a.get();
		}
	}

	public static function getPos(type: ModuleType): Position {
		return getCommonData(type).pos;
	}

	public static function getModule(type: ModuleType): String {
		return getCommonData(type).module;
	}

	public static function getPath(type: ModuleType): String {
		final data = getCommonData(type);
		return if(StringTools.endsWith(data.module, data.name)) {
			data.module;
		} else {
			data.module + "." + data.name;
		}
	}

	public static function getNameOrNative(type: ModuleType): String {
		return getCommonData(type).getNameOrNative();
	}

	public static function getUniqueId(type: ModuleType): String {
		final prefix = switch(type) {
			case TClassDecl(_): "C";
			case TEnumDecl(_): "E";
			case TTypeDecl(_): "T";
			case TAbstract(_): "A";
		}

		final d = getCommonData(type);
		return prefix + "|" + d.pack.join("_") + d.globalName(false);
	}

	public static function equals(type: Null<ModuleType>, other: Null<ModuleType>): Bool {
		if(type == null || other == null) return false;
		return getUniqueId(type) == getUniqueId(other);
	}

	public static function isClass(type: ModuleType): Bool {
		return switch(type) {
			case TClassDecl(_): true;
			case _: false;
		}
	}

	public static function isEnum(type: ModuleType): Bool {
		return switch(type) {
			case TEnumDecl(_): true;
			case _: false;
		}
	}

	public static function isTypedef(type: ModuleType): Bool {
		return switch(type) {
			case TTypeDecl(_): true;
			case _: false;
		}
	}

	public static function isAbstract(type: ModuleType): Bool {
		return switch(type) {
			case TAbstract(_): true;
			case _: false;
		}
	}
}

#end
