package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fieldAccessRawName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.staticCallInfo;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.rails.RailsViewHelperInlining.RailsViewHelperSource;

/**
	Finds the parts of a view expression that change a value.

	A view shows data. `${count++}` and `${total += price}` change it, and a
	later read in the same view then shows another value. In 1.x the template
	printed `++` as a plain read and `+=` as a plain `+`, so the change did not
	happen. Now the ordinary lowering does it, and `check` reports the
	expression as `RHX2037`.

	The report is a warning in major 1, because `${total += price}` showed the
	right value when nothing read `total` again.
	`-D reflaxe_ruby_strict_view_state` makes it an error.

	`hasEffect` also counts the calls that give another value the second time,
	such as `list.pop()` and `Math.random()`. A view-local helper must run such
	an argument once (`RailsViewHelperInlining.runsInPlace`).

	A local that the expression itself declares is not state of the view: an
	inlined function counts in one, and the block of `<for>` owns its item.
**/
class RailsTemplateEffects {
	/** Turns the state-change warning into a compile error. **/
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_view_state";

	/** The Array and Map members that change their receiver. **/
	static final MUTATORS = [
		"clear",
		"insert",
		"pop",
		"push",
		"remove",
		"resize",
		"reverse",
		"set",
		"shift",
		"sort",
		"splice",
		"unshift"
	];

	/** Reports each `++`, `--`, and assignment in the view `node` and in the view-local helpers that it uses. **/
	public static function check(node:TypedExpr, helpers:RailsViewHelperSource):TypedExpr {
		var checked:Map<String, Bool> = [];
		function visit(expr:TypedExpr, own:Map<Int, Bool>):Void {
			walk(expr, own, part -> {
				if (isStateChange(part, own)) {
					report(part);
				}
				switch (part.expr) {
					case TField(_, FStatic(owner, field)):
						var helper = helpers.find(owner.get(), field.get());
						if (helper != null && !checked.exists(helper.owner + "." + helper.field.name)) {
							checked.set(helper.owner + "." + helper.field.name, true);
							visit(helper.body, [for (argument in helper.args) if (argument != null) argument.id => true]);
						}
					case _:
				}
			});
		}
		visit(node, []);
		return node;
	}

	/** True when a second evaluation of `expr` can change a value outside it again, or can give another result. **/
	public static function hasEffect(expr:TypedExpr):Bool {
		var found = false;
		var own:Map<Int, Bool> = [];
		walk(expr, own, part -> found = found || changesOutside(part, own) || isRandomCall(part));
		return found;
	}

	/** Calls `visit` for `expr` and each part of it, and adds each local that they declare to `own` before its reads. **/
	static function walk(expr:TypedExpr, own:Map<Int, Bool>, visit:TypedExpr->Void):Void {
		switch (expr.expr) {
			case TVar(local, _):
				own.set(local.id, true);
			case TFor(local, _, _):
				own.set(local.id, true);
			case TFunction(fn):
				for (arg in fn.args) {
					own.set(arg.v.id, true);
				}
			case TTry(_, catches):
				for (handler in catches) {
					own.set(handler.v.id, true);
				}
			case _:
		}
		visit(expr);
		TypedExprTools.iter(expr, part -> walk(part, own, visit));
	}

	/** True for `++`, `--`, or an assignment itself, not for an expression with one inside. **/
	public static function changesState(expr:TypedExpr):Bool {
		return isStateChange(expr, []);
	}

	/** What `expr` itself changes: the target of `++`, `--`, or an assignment, or the collection that a call changes. Null for every other expression. **/
	public static function changedTarget(expr:TypedExpr):Null<TypedExpr> {
		return switch (expr.expr) {
			case TBinop(OpAssign | OpAssignOp(_), target, _) | TUnop(OpIncrement | OpDecrement, _, target): target;
			case TCall({expr: TField(target, access = (FInstance(_, _, _) | FDynamic(_)))}, _)
				if (MUTATORS.contains(fieldAccessRawName(access)) && isCollection(access)): target;
			case _: null;
		}
	}

	static function isStateChange(expr:TypedExpr, own:Map<Int, Bool>):Bool {
		return expr.expr.match(TBinop(_, _, _) | TUnop(_, _, _)) && changesOutside(expr, own);
	}

	static function changesOutside(expr:TypedExpr, own:Map<Int, Bool>):Bool {
		var target = changedTarget(expr);
		return target != null && !isOwn(target, own);
	}

	static function isRandomCall(expr:TypedExpr):Bool {
		var info = switch (expr.expr) {
			case TCall(callee, _): staticCallInfo(callee);
			case _: null;
		}
		return info != null && ["Math.random", "Std.random"].contains(info.owner + "." + info.name);
	}

	static function isCollection(access:FieldAccess):Bool {
		return switch (access) {
			case FInstance(_.toString() => owner, _, _): owner == "Array" || StringTools.startsWith(owner, "haxe.ds.") || owner == "haxe.IMap";
			case _: true;
		}
	}

	/** True when `target` is stored in a local of the expression: the local itself, or a field or element of it. **/
	static function isOwn(target:TypedExpr, own:Map<Int, Bool>):Bool {
		return switch (unwrap(target).expr) {
			case TLocal(local): own.exists(local.id);
			case TField(inner, _) | TArray(inner, _): isOwn(inner, own);
			case _: false;
		}
	}

	static function report(expr:TypedExpr):Void {
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.VIEW_STATE_CHANGE)
			+ "This view expression changes a value with ++, --, or an assignment. A view shows data, and a later read in the view shows the changed value. "
			+ "Compute the value in the controller, or write the expression without the change (count + 1), and pass it as a typed local.";
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, expr.pos);
		} else {
			Context.warning(message
				+ " This becomes a compile error in the next major release; define "
				+ STRICT_DEFINE
				+ " to make it an error now.",
				expr.pos);
		}
	}
}
#end
