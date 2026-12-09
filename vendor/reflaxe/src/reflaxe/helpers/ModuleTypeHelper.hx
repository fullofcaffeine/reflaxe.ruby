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

		The key is the declaration kind plus `Ref.toString()`. That string is
		not always unique: Haxe prints the `@:native` path of an extern, so
		two externs mapped to the same native name (for example `ruby.Time`
		and `ruby.TimeParsing`, both `@:native("Time")`) print the same key.
		Type-parameter classes can share a path too. A shared key must never
		be served from the memo, because the entry may belong to the other
		declaration (that lost `@:rubyRequire` metadata in one build). So the
		memo only serves keys that occur exactly once among the module types
		Haxe provided for this build; every other key, including keys of
		types not in that list, takes the uncached path.

		Entries are snapshots. Each `Ref.get()` copies the metadata list, so
		code inside the window must not add or remove type-level metadata: a
		cached entry would not see the change, and a write through it could
		erase metadata added through another copy.
	**/
	static var commonDataCache: Null<Map<String, BaseType>> = null;

	/** Keys that name exactly one provided declaration in this build. **/
	static var uniqueCommonDataKeys: Null<Map<String, Bool>> = null;

	/**
		Starts a new, empty memo. `ReflectCompiler.useCompiler` calls this
		before it reads any type, so each build starts without old entries.
	**/
	public static function beginCommonDataCache(providedTypes: Null<Array<ModuleType>>): Void {
		commonDataCache = [];
		final counts: Map<String, Int> = [];
		if(providedTypes != null) {
			for(type in providedTypes) {
				final key = commonDataKey(type);
				counts.set(key, (counts.exists(key) ? counts.get(key) : 0) + 1);
			}
		}
		final unique: Map<String, Bool> = [];
		for(key => count in counts) {
			if(count == 1) unique.set(key, true);
		}
		uniqueCommonDataKeys = unique;
	}

	/**
		Drops the memo and returns `getCommonData` to the uncached path.
	**/
	public static function endCommonDataCache(): Void {
		commonDataCache = null;
		uniqueCommonDataKeys = null;
	}

	static function commonDataKey(type: ModuleType): String {
		return switch(type) {
			case TClassDecl(c): "C" + c.toString();
			case TEnumDecl(e): "E" + e.toString();
			case TTypeDecl(t): "T" + t.toString();
			case TAbstract(a): "A" + a.toString();
		}
	}

	/**
		The memo key of `type`, or `null` when `getCommonData` does not serve
		`type` from the memo: outside the build window, or when the key is
		not unique. A caller can key its own data for the current build by
		this string, and must drop that data when the build ends.
	**/
	public static function memoKey(type: ModuleType): Null<String> {
		final unique = uniqueCommonDataKeys;
		if(unique == null) {
			return null;
		}
		final key = commonDataKey(type);
		return unique.exists(key) ? key : null;
	}

	public static function getCommonData(type: ModuleType): BaseType {
		final cache = commonDataCache;
		final unique = uniqueCommonDataKeys;
		if(cache == null || unique == null) {
			return readCommonData(type);
		}

		final key = commonDataKey(type);
		if(!unique.exists(key)) {
			return readCommonData(type);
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
