package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.compiler.RubyTypeSnapshots;

/** A static variable of an application class that names another class each time its initializer runs. **/
typedef RailsCertainUse = {
	/** The full name of the other class. **/
	final key:String;

	final field:ClassField;
}

/**
	Static initialization that no Rails load order can run.

	Zeitwerk loads a class file on first use, and the class body with its
	static initializers runs then. Pure Ruby output has a loader that can run
	initializers later (`__hx_static_init`); Rails output has none.

	`RubyStaticInitOrder` knows what each class reaches, but that includes code
	in a branch that does not run, and compile-time declarations of Rails
	artifacts. This module judges only what always runs: the first use of such
	a class raises `NameError` in every load order.

	That is a warning in 1.x. An application in development mode loads a class
	only on first use, so it can run with two such classes that nothing uses.
	The strict define makes it an error.
**/
class RailsLoadCycles {
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_rails_load_cycles";

	/**
		The classes whose Ruby constant `initializer` always reads: not in a
		function, a branch, a loop, the right side of `&&` and `||`, or a
		`try`.
	**/
	public static function certainUses(initializer:TypedExpr):Array<ClassType> {
		var found:Array<ClassType> = [];
		function visit(expr:TypedExpr):Void {
			switch (expr.expr) {
				case TFunction(_) | TTry(_, _):
				case TIf(always, _, _) | TSwitch(always, _, _) | TWhile(always, _, true) | TFor(_, always, _) | TBinop(OpBoolAnd | OpBoolOr, always, _):
					visit(always);
				case TWhile(_, _, false):
				case TTypeExpr(TClassDecl(ref)):
					found.push(RubyTypeSnapshots.classOf(ref));
				case TField(_, FStatic(ref, _)):
					found.push(RubyTypeSnapshots.classOf(ref));
				case TNew(ref, _, _):
					TypedExprTools.iter(expr, visit);
					found.push(RubyTypeSnapshots.classOf(ref));
				case _:
					TypedExprTools.iter(expr, visit);
			}
		}
		visit(initializer);
		return found;
	}

	/**
		Reports each cycle of certain uses once, at the static variable of its
		first class. `uses` holds the plain application classes of the build in a
		fixed order; a class that it does not hold is not part of a cycle.
	**/
	public static function report(classes:Array<String>, uses:Map<String, Array<RailsCertainUse>>):Void {
		var reported:Map<String, Bool> = [];
		for (start in classes) {
			if (reported.exists(start)) {
				continue;
			}
			var path = pathBack(start, uses);
			if (path == null) {
				continue;
			}
			var steps:Array<String> = [];
			var owner = start;
			for (use in path) {
				reported.set(owner, true);
				steps.push(owner + "." + use.field.name + " uses " + use.key);
				owner = use.key;
			}
			var strict = Context.defined(STRICT_DEFINE);
			var message = "Static initializers need each other: "
				+ steps.join(", and ")
				+ ". Rails loads a class file on first use and runs its static initializers then, so one of these classes does not exist yet "
				+
				"in every load order (Ruby raises NameError). Compute one of the values on first use instead (a static function that caches its result), or move it to another class."
				+ (strict ? "" : ' This is a warning in 1.x; -D $STRICT_DEFINE makes it an error.');
			if (strict) {
				Context.error(message, path[0].field.pos);
			} else {
				Context.warning(message, path[0].field.pos);
			}
		}
	}

	/** The shortest way from `start` through certain uses back to `start`, or null. **/
	static function pathBack(start:String, uses:Map<String, Array<RailsCertainUse>>):Null<Array<RailsCertainUse>> {
		var queue:Array<Array<RailsCertainUse>> = [[]];
		var seen:Map<String, Bool> = [];
		while (queue.length > 0) {
			var path = queue.shift();
			var last = path.length == 0 ? start : path[path.length - 1].key;
			for (use in uses.get(last) ?? []) {
				if (use.key == start && path.length > 0) {
					return path.concat([use]);
				}
				if (use.key != start && uses.exists(use.key) && !seen.exists(use.key)) {
					seen.set(use.key, true);
					queue.push(path.concat([use]));
				}
			}
		}
		return null;
	}

	/** Says that the `__init__` of `owner` is left out, because `target` cannot load while `owner` loads. **/
	public static function warnClassInit(owner:String, target:String, pos:Position):Void {
		Context.warning("`__init__` of "
			+ owner
			+ " is not written to the Rails output: it uses "
			+ target
			+ ", and "
			+ target
			+ " needs "
			+ owner
			+ " loaded first. When Rails loads "
			+ target
			+ " first, the code would run before "
			+ target
			+ " exists. Move the code to a static function, and call it on first use or from a Rails initializer (config.to_prepare).",
			pos);
	}
}
#end
