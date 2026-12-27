package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TVar;
import reflaxe.ruby.naming.RubyNaming;

/** The Ruby local names of one method, function value, or template subtree. **/
typedef LocalNameScope = {
	/** The Ruby name of each Haxe local, by variable id. **/
	names:Map<Int, String>,

	/** How many names each base has had; the next name of a base is `base__hx<count>`. **/
	nextByBase:Map<String, Int>,

	/** Haxe's `_gthis` copies of `this` for closures, which lower to `self`, by variable id. **/
	capturedSelfAliases:Map<Int, Bool>,

	// Typed template `locals` objects while a template subtree is lowered; see
	// `RailsTemplateRubyScope`.
	?templateObjects:Map<Int, Bool>,

	/** Plain names that only a block parameter or block local of an ended block had; see `RubyLocalNames.blockParameter`. **/
	?endedBlockNames:Map<String, Bool>,

	/** For each block being named, innermost last, the plain names of its block locals; see `RubyLocalNames.blockLocal`. **/
	?openBlockLocals:Array<Array<String>>
}

/**
	Owns the Ruby name of each local in a method.

	Ruby gives a method one scope for its locals, while Haxe gives every block
	its own. Two Haxe locals with the same name in one method therefore get
	different Ruby names: the first keeps the plain name and each later one adds
	`__hx<N>`, so one Ruby local never stands for two Haxe locals.

	A Ruby block parameter is the exception. It is a new variable of its block,
	and Ruby forgets it when the block ends. A lambda parameter is the same,
	because a Ruby lambda is a block. `blockParameter` and `blockParameters`
	therefore let the parameter of a loop block, of a lambda, or of a block
	that a Ruby method takes, take a plain name again after the block that had
	it has ended. They never let a parameter shadow a local that the code can
	still see (RuboCop's `Lint/ShadowingOuterLocalVariable`).

	A local that Ruby first assigns inside a block is also a variable of that
	block alone, so `blockLocal` gives the same plain names to the
	locals that the compiler makes in a block body.
**/
class RubyLocalNames {
	/** A new scope with no names. **/
	public static function scope():LocalNameScope {
		return {names: [], nextByBase: [], capturedSelfAliases: []};
	}

	/** The Ruby name of the Haxe local `v`, given on first use. **/
	public static function local(scope:LocalNameScope, v:TVar):String {
		var existing = scope.names.get(v.id);
		if (existing != null) {
			return existing;
		}
		var name = allocate(scope, RubyNaming.toLocalName(v.name));
		scope.names.set(v.id, name);
		return name;
	}

	/** A new name for a compiler local, such as a loop counter, under the same rules. **/
	public static function synthetic(scope:LocalNameScope, base:String):String {
		return allocate(scope, RubyNaming.toLocalName(base));
	}

	/** Reserves a Ruby-owned local such as a required keyword binding. **/
	public static function reserve(scope:LocalNameScope, name:String):Void {
		if (!scope.nextByBase.exists(name)) {
			scope.nextByBase.set(name, 1);
		}
		scope.endedBlockNames?.remove(name);
	}

	/**
		Names `v`, the parameter of a Ruby block, while `build` lowers the block,
		and returns what `build` returns.

		The parameter takes the plain name of `v` when no local of the method
		has that name, or when only the parameter of a block that has already
		ended had it. A local declared before the block, a parameter of an
		enclosing block, and a reserved name all keep the name taken, so the
		parameter gets the usual `__hx<N>` name instead and shadows nothing.
		The block can therefore read and write every outer local it names, and
		every outer local keeps its value after the block.

		The count of the base grows as for any other name, so every other local
		of the method keeps the name it would have had. A local declared after
		the block can never take the plain name: it gets `__hx<N>`, and the
		parameter is invisible outside its block in any case.
	**/
	public static function blockParameter<T>(scope:LocalNameScope, v:TVar, build:String->T):T {
		var existing = scope.names.get(v.id);
		return existing != null ? build(existing) : blockName(scope, v, RubyNaming.toLocalName(v.name), build);
	}

	/**
		A name for a compiler local that the body of the innermost block being
		named (`blockParameter`, `blockParameters`) assigns before any other
		use, such as the block value that a method-value adapter takes from
		`*haxe_args`. The caller must emit that assignment inside the block.

		Ruby makes a local that a block assigns first a variable of that block
		when no local of the enclosing code is visible with the name there, and
		forgets it when the block ends. So the local takes its plain name by the
		rule of a block parameter: when no local of the method, no parameter or
		local of an enclosing block, and no reserved name has it, or only a
		block that has ended had it. Otherwise it gets the usual `__hx<N>`
		name, so the block never writes an outer local. The plain name is free
		again when the block ends. Outside a block being named this is
		`synthetic`.
	**/
	public static function blockLocal(scope:LocalNameScope, base:String):String {
		var open = scope.openBlockLocals;
		var name = RubyNaming.toLocalName(base);
		if (open == null || open.length == 0 || !plainAvailable(scope, name)) {
			return allocate(scope, name);
		}
		takePlain(scope, name);
		open[open.length - 1].push(name);
		return name;
	}

	/** Names a compiler-made block parameter, such as the character of `each_char`, by the rules of `blockParameter`. **/
	public static function syntheticBlockParameter<T>(scope:LocalNameScope, base:String, build:String->T):T {
		return blockName(scope, null, RubyNaming.toLocalName(base), build);
	}

	/**
		Names the parameters `vars` of a Ruby lambda or block while `build`
		lowers its body, and returns what `build` returns.

		Each parameter follows the rules of `blockParameter`, in order, and all
		of them stay taken until `build` returns: a later parameter of the same
		function, and every parameter of a nested block or lambda, sees the
		earlier ones. A lambda can run long after it is made, but Ruby binds each
		name in its body where the lambda is written, and a local declared after
		the lambda gets `__hx<N>`, so later code never changes what the body reads.
	**/
	public static function blockParameters<T>(scope:LocalNameScope, vars:Array<TVar>, build:Array<String>->T):T {
		return parametersFrom(scope, [for (v in vars) v], [for (v in vars) RubyNaming.toLocalName(v.name)], [], build);
	}

	/** Names compiler-made block parameters, such as the entry and map of `each_with_object`, by the rules of `blockParameters`. **/
	public static function syntheticBlockParameters<T>(scope:LocalNameScope, bases:Array<String>, build:Array<String>->T):T {
		return parametersFrom(scope, [for (_ in bases) null], [for (base in bases) RubyNaming.toLocalName(base)], [], build);
	}

	/** Names parameter `names.length` and the ones after it, then calls `build` with every name. **/
	static function parametersFrom<T>(scope:LocalNameScope, vars:Array<Null<TVar>>, bases:Array<String>, names:Array<String>, build:Array<String>->T):T {
		if (names.length == bases.length) {
			return build(names);
		}
		var v = vars[names.length];
		var next = (name:String) -> parametersFrom(scope, vars, bases, names.concat([name]), build);
		var existing = v == null ? null : scope.names.get(v.id);
		return existing != null ? next(existing) : blockName(scope, v, bases[names.length], next);
	}

	static function blockName<T>(scope:LocalNameScope, v:Null<TVar>, base:String, build:String->T):T {
		var plain = plainAvailable(scope, base);
		var name = base;
		if (plain) {
			takePlain(scope, base);
		} else {
			name = allocate(scope, base);
		}
		if (v != null) {
			scope.names.set(v.id, name);
		}
		if (scope.openBlockLocals == null) {
			scope.openBlockLocals = [];
		}
		var locals:Array<String> = [];
		scope.openBlockLocals.push(locals);
		var result = build(name);
		scope.openBlockLocals.pop();
		if (plain) {
			locals.push(base);
		}
		if (locals.length > 0 && scope.endedBlockNames == null) {
			scope.endedBlockNames = [];
		}
		for (ended in locals) {
			scope.endedBlockNames.set(ended, true);
		}
		return result;
	}

	/** True when a local that is visible now has the Ruby name `name`. **/
	public static function hasLocal(scope:Null<LocalNameScope>, name:String):Bool {
		return scope != null && !plainAvailable(scope, name);
	}

	/** Whether a block parameter or block local may take the plain name `base`: no local has it, or only one of an ended block. **/
	static function plainAvailable(scope:LocalNameScope, base:String):Bool {
		var ended = scope.endedBlockNames;
		return base != "self" && (!scope.nextByBase.exists(base) || (ended != null && ended.exists(base)));
	}

	/** Takes the plain name `base` for a block parameter or block local; the count of the base grows as for any other name. **/
	static function takePlain(scope:LocalNameScope, base:String):Void {
		scope.endedBlockNames?.remove(base);
		scope.nextByBase.set(base, (scope.nextByBase.get(base) ?? 0) + 1);
	}

	static function allocate(scope:LocalNameScope, base:String):String {
		var next = scope.nextByBase.exists(base) ? scope.nextByBase.get(base) : 0;
		scope.nextByBase.set(base, next + 1);
		return next == 0 && base != "self" ? base : base + "__hx" + Std.string(next);
	}
}
#end
