package reflaxe.ruby.naming;

#if macro
import haxe.macro.Type.BaseType;
import haxe.macro.Type.MetaAccess;
import reflaxe.macros.UserCode;

/**
	`@:native("Billing::Invoice")` on a type that Haxe owns.

	On an `extern` the text is only a reference. On a compiled type it also says
	where Ruby defines the type. Haxe applies `@:native` itself after typing: it
	splits the text at each dot into a package and a name, and it does not know
	`::`. So `apply` writes the dotted form while Haxe builds the type, and
	packages, modules, and files then follow as for a type that is declared there.
	A dotted name in the metadata is therefore already in `pack` and `name`.

	For a Rails class the path starts with the directory of its kind, as the
	package of a class such as `models.billing.Invoice` does.
**/
class RubyNativePath {
	/** Rewrites a name with `::` to the path that Haxe applies. `rootOf` gives the Rails directory of the class, or null. **/
	public static function apply(type:BaseType, rootOf:() -> Null<String>):Void {
		var native = namesDefinition(type) ? RubyMemberNames.nativeNameOf(type.meta) : null;
		if (native == null || native.indexOf("::") < 0) {
			return;
		}
		var parts = native.split("::");
		for (part in parts) {
			if (!~/^[A-Z][A-Za-z0-9_]*$/.match(part) || RubyNaming.modulePath([part])[0] != part) {
				UserCode.fail('@:native("$native") cannot name this type: Ruby would get `'
					+ [for (part in parts) RubyNaming.modulePath([part])[0]].join("::") +
						"`. Start each part with a capital letter, write it without `_`, and do not use a name of Ruby itself.",
					type.pos);
				return;
			}
		}
		var root = rootOf();
		type.meta.remove(":native");
		type.meta.add(":native", [macro $v{(root == null ? [] : [root]).concat(parts).join(".")}], type.pos);
	}

	/** The text of `@:native`. Null for a dotted name: Haxe has put it in the package and the name. **/
	public static function referenceName(meta:Null<MetaAccess>):Null<String> {
		var native = RubyMemberNames.nativeNameOf(meta);
		return native == null || native.indexOf(".") >= 0 ? null : native;
	}

	/**
		The `@:native` name of a class, interface or enum, as other code writes it.
		For a compiled type this is the name of its definition: `Step_One` gives
		`StepOne`, as for a type with that name in Haxe.
	**/
	public static function constantName(type:BaseType):Null<String> {
		var native = referenceName(type.meta);
		return native == null || !namesDefinition(type) || native.indexOf("::") >= 0 ? native : RubyNaming.toConstantName(native);
	}

	/** False for a type without Ruby output: its `@:native` names a constant that Ruby has already. **/
	public static function namesDefinition(type:BaseType):Bool {
		return !type.isExtern && !type.meta.has(":rubyNoEmit") && !type.meta.has(":railsNoEmit");
	}

	/**
		The package and name that the output uses. Before Haxe applies `@:native`,
		so in a macro, `pack` and `name` are still those of the source.
	**/
	public static function identity(type:BaseType, root:String):{pack:Array<String>, name:String} {
		var native = namesDefinition(type) ? RubyMemberNames.nativeNameOf(type.meta) : null;
		if (native == null) {
			return {pack: type.pack, name: type.name};
		}
		var parts = native.split("::").join(".").split(".");
		var name = parts.pop();
		return {pack: parts.length == 0 || parts[0] == root ? parts : [root].concat(parts), name: name};
	}
}
#end
