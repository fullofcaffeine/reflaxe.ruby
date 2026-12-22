package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;

/**
	Ruby local names for one template subtree that the ordinary compiler lowers.

	`bound` maps the Haxe variable id of each template local to its ERB name.
	`reserved` lists every Ruby local that the ERB method scope already owns, so
	a local of the subtree that has the same name gets a new one. `objects`
	holds the ids of typed `locals` objects, whose field reads are partial
	locals.
**/
typedef RailsTemplateRubyNames = {
	final bound:Map<Int, String>;
	final reserved:Array<String>;
	final objects:Map<Int, Bool>;
}

/**
	Name scope for template Ruby that the ERB printer does not write itself.

	The template printer writes most `${...}` values as ERB Ruby. A function,
	an object literal, a block and a few other forms go to the ordinary
	compiler instead, and the printed Ruby lands in an ERB tag. A compiled ERB
	template is one Ruby method: its partial locals, `<for>` block parameters
	and form builder are locals of that method, and a Ruby lambda closes over
	them. So the subtree must be lowered in the template's scope, not in the
	scope of whatever method the compiler lowered last:

	- A template local keeps its ERB name (`limit`, `sample_user_id`).
	- A field of a typed `locals` object is the partial local of that name
	  (`locals.limit` is `limit`), as in the template printer.
	- A local that the subtree declares, an inline temporary included, gets a
	  name that differs from every ERB local and from every other local of
	  the subtree. A Ruby lambda
	  that assigns `limit` would otherwise overwrite the partial local
	  `limit`. The ordinary allocator adds the suffix (`limit__hx1`), and it
	  stays in the output: the name is chosen in the AST, not repaired in the
	  printed text.
	- A view-local helper argument is not a Ruby local: the printer
	  substitutes the caller's printed argument for it. A subtree that reads
	  one is a compile error, because the ordinary compiler would print the
	  Haxe name of the argument: a `NameError` when Rails renders, or a read
	  of an unrelated template local that has the same name.

	Each subtree starts from a new scope with the ERB names reserved, so the
	names do not depend on the order in which templates compile. This module
	only collects names and reports errors; `RubyCompiler` installs the scope.
**/
class RailsTemplateRubyScope {
	/**
		Collects the names for `subtree`.

		`localNames` maps template variable ids to their ERB names, and
		`substituted` marks the ids among them that are helper arguments.
		`objectFields` are the partial locals of the typed `locals` objects in
		`localObjects`. `formBuilder` is the form builder block parameter, or
		null outside `<form_with>`.
	**/
	public static function names(subtree:TypedExpr, localNames:Map<Int, String>, substituted:Map<Int, RailsTemplateCode>, localObjects:Map<Int, String>,
			objectFields:Array<String>, formBuilder:Null<String>):RailsTemplateRubyNames {
		rejectSubstitutedReads(subtree, substituted);
		var bound:Map<Int, String> = [];
		var reserved = objectFields.copy();
		for (id => name in localNames) {
			if (!substituted.exists(id)) {
				bound.set(id, name);
				reserved.push(name);
			}
		}
		if (formBuilder != null) {
			reserved.push(formBuilder);
		}
		return {bound: bound, reserved: reserved, objects: [for (id in localObjects.keys()) id => true]};
	}

	/**
		The field access of `expr` when it reads a field of a typed `locals`
		object in `objects`, or null. The caller lowers it to the partial local.
	**/
	public static function objectField(expr:TypedExpr, objects:Null<Map<Int, Bool>>):Null<FieldAccess> {
		if (objects == null) {
			return null;
		}
		return switch (expr.expr) {
			case TField({expr: TLocal(v)}, access) if (objects.exists(v.id)): access;
			case _: null;
		}
	}

	static function rejectSubstitutedReads(expr:TypedExpr, substituted:Map<Int, RailsTemplateCode>):Void {
		switch (expr.expr) {
			case TLocal(v) if (substituted.exists(v.id)):
				Context.error("This template expression reads the view-local helper argument \""
					+ v.name
					+ "\" inside a function, object literal, or block. RailsHx inlines a helper by writing the caller's argument in place of each read "
					+ "and cannot do that inside these forms, so the Ruby would read a name that the template does not define, or an unrelated local. "
					+ "Read the argument outside these forms, or compute the value in the controller and pass it to the template as a typed local.",
					expr.pos);
			case _:
				TypedExprTools.iter(expr, child -> rejectSubstitutedReads(child, substituted));
		}
	}
}
#end
