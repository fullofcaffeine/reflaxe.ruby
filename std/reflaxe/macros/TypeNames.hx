package reflaxe.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

/**
	Finds the type that a name in user code means.

	`Context.getType` throws for a name without a type, and a macro that does
	not catch it ends the compile with an "Uncaught exception" and the stack of
	the macro. It also knows the imports of a file only while Haxe types that
	file. Code that runs later, such as the compiler, gets the name as written.
	So a name in metadata has two steps: `qualify` runs in the build macro and
	writes the full path into the metadata, and `metadataType` reads it later.
**/
class TypeNames {
	/** The type of `path`, or null when there is none. **/
	public static function find(path:String):Null<Type> {
		return try Context.getType(path) catch (_:haxe.Exception) null;
	}

	/** The class of `path`, also through an `import ... as` name, or null. **/
	public static function findClass(path:String):Null<ClassType> {
		return classOf(find(path));
	}

	/** Reports a name without a type with the words that Haxe uses. **/
	public static function notFound(path:String, pos:Position):Void {
		Context.error("Type not found : " + path, pos);
	}

	/**
		Writes the full path into the `metaName` entries of `owner` that name a
		class. Call it from a build macro, where the imports of the file apply.
		A name without a class stays as it is, so the reader can report it. A
		private class also stays, because it has no path.
	**/
	public static function qualify(owner:ClassType, metaName:String):Void {
		var entries = owner.meta.extract(metaName);
		if (!Lambda.exists(entries, entry -> qualified(entry) != null)) {
			return;
		}
		owner.meta.remove(metaName);
		for (entry in entries) {
			owner.meta.add(metaName, qualified(entry) ?? entry.params ?? [], entry.pos);
		}
	}

	/** The parameters of `entry` with the full path of its class, or null when there is nothing to change. **/
	static function qualified(entry:MetadataEntry):Null<Array<Expr>> {
		if (entry.params == null || entry.params.length == 0) {
			return null;
		}
		var expr = entry.params[0];
		var path = pathOf(expr);
		// A path that starts with a package does not depend on the imports.
		if (path == null || !~/^[A-Z]/.match(path)) {
			return null;
		}
		var named = findClass(path);
		if (named == null || named.isPrivate) {
			return null;
		}
		var parts = named.module.split(".");
		if (parts[parts.length - 1] != named.name) {
			parts.push(named.name);
		}
		if (parts.join(".") == path) {
			return null;
		}
		var full:Expr = {expr: EConst(CIdent(parts[0])), pos: expr.pos};
		for (part in parts.slice(1)) {
			full = {expr: EField(full, part), pos: expr.pos};
		}
		return [full].concat(entry.params.slice(1));
	}

	/**
		The type that a metadata parameter of `owner` names: the path as written
		or as `qualify` wrote it, or a type of the module of `owner`.
	**/
	public static function metadataType(path:String, owner:Null<ClassType>):Null<Type> {
		var found = find(path);
		if (found != null || owner == null || path.indexOf(".") != -1 || owner.module == null || owner.module == "") {
			return found;
		}
		return find(owner.module + "." + path) ?? privateClass(owner.module, path);
	}

	/** The class that `metadataType` finds, or null. **/
	public static function metadataClass(path:String, owner:Null<ClassType>):Null<ClassType> {
		return classOf(metadataType(path, owner));
	}

	/** The private class `name` of `module`, or null. `Context.getType` does not find a private type by its path. **/
	public static function privateClass(module:String, name:String):Null<Type> {
		return Lambda.find(Context.getModule(module), type -> switch (type) {
			case TInst(ref, _): ref.get().name == name;
			case _: false;
		});
	}

	/** The text of a type path such as `models.Todo`, or null for another expression. **/
	public static function pathOf(expr:Expr):Null<String> {
		return switch (expr.expr) {
			case EConst(CIdent(name)): name;
			case EField(target, field):
				var parent = pathOf(target);
				parent == null ? null : parent + "." + field;
			case _: null;
		}
	}

	static function classOf(type:Null<Type>):Null<ClassType> {
		return switch (type == null ? null : Context.follow(type)) {
			case TInst(ref, _): ref.get();
			case _: null;
		}
	}
}
#end
