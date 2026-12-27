package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import reflaxe.ruby.naming.RubyNaming;

/**
	Static initializers that reach code through an override or an interface.

	`RubyStaticInitOrder` follows a call to the method that its static type
	names. `Shapes.first.label()` can run the `label` of a subclass, and that
	body can name a class whose file is not loaded yet: `NameError`. The Haxe
	interpreter does not follow such a call either. There the class exists, and
	only its static variables are still null.

	Loading the class earlier would change the order of a program that works,
	because the search cannot know which method a call runs. So the order
	stays, and `lines` registers such a class with Ruby's `autoload` just before
	the initializers run. Ruby then loads the file when, and only when, the
	constant is used before its turn, which was the `NameError` case.
**/
class RubyInitDispatch {
	/**
		The class whose `method` runs for an object of class `created` behind the
		static type `declared`, or null: when `created` is not a `declared`, and
		when the static type names the right method already.
	**/
	public static function implementation(created:ClassType, declared:ClassType, method:String):Null<{owner:ClassType, field:ClassField}> {
		if (isSame(created, declared) || !isSubtype(created, declared)) {
			return null;
		}
		var owner:Null<ClassType> = created;
		while (owner != null && !isSame(owner, declared)) {
			for (field in owner.fields.get()) {
				if (field.name == method) {
					return {owner: owner, field: field};
				}
			}
			owner = owner.superClass == null ? null : RubyTypeSnapshots.classOf(owner.superClass.t);
		}
		return null;
	}

	static function isSubtype(type:ClassType, target:ClassType):Bool {
		return isSame(type, target)
			|| (type.superClass != null && isSubtype(RubyTypeSnapshots.classOf(type.superClass.t), target))
			|| Lambda.exists(type.interfaces, implemented -> isSubtype(RubyTypeSnapshots.classOf(implemented.t), target));
	}

	static function isSame(left:ClassType, right:ClassType):Bool {
		return left.name == right.name && left.pack.join(".") == right.pack.join(".");
	}

	/**
		True when `autoload` can find the constant of `type` in a module that the
		loader may open: a package. A private type is a constant of its owner
		class, and a Ruby module can have a name of its own.
	**/
	public static function canAutoload(type:ClassType):Bool {
		return !Lambda.exists(type.pack, part -> part.charAt(0) == "_" || part == "sys")
			&& !type.meta.has(":rubyModule")
			&& !type.meta.has(":rubyConcern");
	}

	/** The loader lines that register the files of `types`; `pathOf` gives the output path. **/
	public static function lines(types:Array<ClassType>, pathOf:ClassType->String, quote:String->String):Array<String> {
		if (types.length == 0) {
			return [];
		}
		var out = [
			"# The next initializers can reach these classes through an override or an interface."
		];
		for (type in types) {
			var path = pathOf(type);
			var modules = RubyNamespaceRoot.qualify(RubyNaming.modulePath(type.pack)
				.concat([RubyOutputLayout.ownedClassConstant(type.pack, type.name)])
				.join("::"))
				.split("::");
			var constant = modules.pop();
			out.push([for (name in modules) "module " + name + "; "].join("") + "autoload :" + constant + ", File.join(__dir__, "
				+ quote(path.substr(0, path.length - 3)) + ")" + [for (_ in modules) "; end"].join(""));
		}
		return out;
	}
}
#end
