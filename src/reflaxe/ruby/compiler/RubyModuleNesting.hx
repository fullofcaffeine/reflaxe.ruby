package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.naming.RubyNaming;

/**
	Nests the declaration of one Haxe type in the Ruby modules of its package.

	`haxe.ds.StringMap` is declared as `module Haxe; module Ds; class StringMap`.
	Nested bodies, not the compact `Haxe::Ds::StringMap` form, are what let a
	generated reference resolve in the enclosing modules before `Object`; the
	opt-in namespace root (`RubyNamespaceRoot`) depends on that.

	A package part is a `module`, with two exceptions. `sys` is the `Sys`
	class. A part with a leading underscore is the private implementation
	package that Haxe names after its owner (`haxe.ds._List.ListIterator`,
	`_Any.Any_Impl_`); Ruby must reopen the owner with its own keyword, so a
	class owner is reopened with `class`. `ownerIsModule` answers for the
	metadata that turns a Haxe class into a Ruby module, which `RubyCompiler`
	owns.

	One group of private types cannot be nested. In `class Dog extends Base`
	with a private `Base` in the same module, Ruby needs `Base` before it can
	create `Dog`, and `Dog::Base` needs `Dog` first. `reset` finds such owners.
	Every private type of that module then goes to a module beside the owner:
	`DogPrivate::Base` in `dog_private/base.rb`. All of them move, because a
	base class can use its siblings while it loads. Such a program raised
	"superclass mismatch" before, so no working output changes a name.
**/
class RubyModuleNesting {
	/**
		Starts a build with `types` and names the holder modules. `pathOf` is
		the Ruby constant of a class. An owner whose constant is not the one
		that its private types reopen, such as a Rails controller, needs no holder.
	**/
	public static function reset(types:Array<ModuleType>, pathOf:ClassType->String):Void {
		RubyNaming.useHolders(null);
		// Printed paths first: a declaration is encoded again for each `Ref.get()`.
		var owners:Map<String, Array<String>> = [];
		var classes:Map<String, Ref<ClassType>> = [];
		for (type in types) {
			switch (type) {
				case TClassDecl(ref):
					var path = ref.toString();
					classes.set(path, ref);
					var pack = path.split(".");
					pack.pop();
					if (pack.length > 0 && isPrivateImplementationPart(pack[pack.length - 1])) {
						owners.set(ownerPack(pack, pack.length - 1).join("."), pack);
					}
				case _:
			}
		}
		var holders:Map<String, String> = [];
		for (path => pack in owners) {
			var owner = classes.get(path);
			if (owner == null) {
				continue;
			}
			var type = RubyTypeSnapshots.classOf(owner);
			if (type.superClass != null
				&& pathOf(type) == RubyNaming.modulePath(pack).join("::")
				&& classLineNeeds(RubyTypeSnapshots.classOf(type.superClass.t), pack.join("."))) {
				holders.set(pack.join("."), freeName(type, types));
			}
		}
		if (holders.keys().hasNext()) {
			RubyNaming.useHolders(holders);
		}
	}

	/** True when Ruby must load a type of package `pack` before a subclass of `type`: `type` itself, a base class, or an interface of one. **/
	static function classLineNeeds(type:ClassType, pack:String):Bool {
		return type.pack.join(".") == pack
			|| (type.superClass != null && classLineNeeds(RubyTypeSnapshots.classOf(type.superClass.t), pack))
			|| Lambda.exists(type.interfaces, implemented -> classLineNeeds(RubyTypeSnapshots.classOf(implemented.t), pack));
	}

	/** `DogPrivate`, or `DogPrivatePrivate` when a type beside `Dog` has the first name. **/
	static function freeName(owner:ClassType, types:Array<ModuleType>):String {
		var taken = [
			for (type in types) {
				var path = switch (type) {
					case TClassDecl(ref): ref.toString();
					case TEnumDecl(ref): ref.toString();
					case TAbstract(ref): ref.toString();
					case TTypeDecl(_): "";
				}
				var pack = path.split(".");
				var name = pack.pop();
				if (pack.join(".") == owner.pack.join(".")) RubyNaming.toConstantName(name);
			}
		];
		var name = owner.name + "Private";
		while (taken.contains(RubyNaming.toConstantName(name))) {
			name += "Private";
		}
		return name;
	}

	/**
		Returns `statement` nested in the modules of `pack`. Pure Ruby output
		also nests the result below the namespace root; Rails output passes
		`rooted` false.
	**/
	public static function wrap(pack:Array<String>, statement:RubyStatement, ownerIsModule:ClassType->Bool, rooted:Bool):RubyStatement {
		var wrapped = statement;
		var constants = RubyNaming.modulePath(pack);
		// The holder is a plain module; only the last part can be one.
		var held = pack != null && RubyNaming.holderOf(pack) != null;
		var i = pack == null ? -1 : pack.length - 1;
		while (i >= 0) {
			var constant = constants[i];
			wrapped = i == 0
				&& pack[i] == "sys" ? RubyClassDecl(constant,
					[wrapped]) : !held
				&& isPrivateImplementationPart(pack[i])
				&& ownerIsClass(pack, i, ownerIsModule) ? RubyClassDecl(constant, [wrapped]) : RubyModuleDecl(constant, [wrapped]);
			i -= 1;
		}
		return rooted ? RubyNamespaceRoot.wrap(wrapped) : wrapped;
	}

	/** The private class `name` of `module`, or null. `Context.getType` does not find a private type by its path. **/
	public static function privateClass(module:String, name:String):Null<Type> {
		return Lambda.find(Context.getModule(module), type -> switch (type) {
			case TInst(ref, _): ref.get().name == name;
			case _: false;
		});
	}

	static function isPrivateImplementationPart(part:String):Bool {
		return part != null && part.length > 1 && part.charAt(0) == "_";
	}

	/** The path of the type that the private implementation part `pack[index]` belongs to. **/
	static function ownerPack(pack:Array<String>, index:Int):Array<String> {
		return pack.slice(0, index).concat([pack[index].substr(1)]);
	}

	// Abstracts, enums and interfaces are Ruby modules; so is Haxe `Math` (`HxMath`).
	static function ownerIsClass(pack:Array<String>, index:Int, ownerIsModule:ClassType->Bool):Bool {
		try {
			return switch (Context.getType(ownerPack(pack, index).join("."))) {
				case TInst(t, _): var classType = t.get(); !classType.isInterface && !ownerIsModule(classType) && !(classType.pack.length == 0
						&& classType.name == "Math");
				case _:
					false;
			}
		} catch (_:haxe.Exception) {
			return false;
		}
	}
}
#end
