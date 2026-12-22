package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.data.ClassFuncArg;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

/** One static function of a view class, as the template printer inlines it. **/
typedef RailsTemplateHelper = {
	owner:String,
	field:ClassField,
	args:Array<ClassFuncArg>,
	body:TypedExpr,
	// First helper statement that `body` does not include; an error at a call.
	droppedStatement:Null<Position>,
	ret:Type
}

/** What the template printer knows about the static fields of view classes. **/
typedef RailsViewHelperSource = {
	/** The helper that a static field names, or null. **/
	var find:(owner:ClassType, field:ClassField) -> Null<RailsTemplateHelper>;

	/** Reports each reason why one use of a helper has no value, and gives false when there is one. **/
	var check:(helper:RailsTemplateHelper, argumentCount:Int, pos:Position) -> Bool;
}

/**
	Puts the body of a view-local helper in place of its call in a template
	subtree that the ordinary compiler lowers.

	A view class has no Ruby file, so a call that reaches Ruby as
	`Views::Card.label(...)` raises NameError when Rails renders
	(haxe_ruby-5ef1.61). The template printer inlines the calls that it prints
	itself. A nested ternary, the block of an inlined Haxe function, a lambda, and
	an object literal go to the ordinary compiler, and `inlined` changes that
	typed tree first.

	An argument is evaluated once and before the body, as Haxe does: a literal or
	a plain read of a local takes the place of each read, and every other
	argument gets a new local in a block around the body. A static field of a view
	class that holds a literal has no Ruby constant either, so its literal takes
	its place.
**/
class RailsViewHelperInlining {
	/** Ids of the locals that this module makes. Haxe uses positive ids. **/
	static var lastLocalId = 0;

	/** `expr` with each use of a view-local helper and of a literal static field replaced, or `expr` itself when it has none. `active` names the helpers whose bodies are being inlined. **/
	public static function inlined(expr:TypedExpr, source:RailsViewHelperSource, active:Array<String>):TypedExpr {
		if (!readsViewClass(expr, source)) {
			return expr;
		}
		return switch (expr.expr) {
			case TCall(callee, params) if (helperOf(callee, source) != null):
				var helper = helperOf(callee, source);
				var values = [for (param in params) inlined(param, source, active)];
				source.check(helper, params.length, expr.pos) ? call(helper, values, expr, source, active) : expr;
			// The helper as a function value: `names.map(label)`.
			case TField(_, _) if (helperOf(expr, source) != null):
				var helper = helperOf(expr, source);
				source.check(helper, helper.args.length, expr.pos) ? functionValue(helper, expr, source, active) : expr;
			case TField(_, _) if (literalOf(expr) != null):
				literalOf(expr);
			case _:
				TypedExprTools.map(expr, child -> inlined(child, source, active));
		}
	}

	/** True for a helper that returns `String`, `Bool`, `Int`, or `Float`, the values that a text or attribute expression can print. **/
	public static function returnsScalar(helper:RailsTemplateHelper):Bool {
		return switch (TypeTools.follow(helper.ret)) {
			case TAbstract(ref, _): ["Bool", "Int", "Float"].contains(ref.toString());
			case TInst(ref, _): ref.toString() == "String";
			case _: false;
		}
	}

	/** Reports a helper that calls itself: its body cannot be written into the template. **/
	public static function rejectRecursion(helper:RailsTemplateHelper, active:Array<String>, pos:Position):Bool {
		var name = helper.owner + "." + helper.field.name;
		if (!active.contains(name)) {
			return false;
		}
		Context.error(RailsViewHelperDiagnostics.recursive(name), pos);
		return true;
	}

	static function call(helper:RailsTemplateHelper, values:Array<TypedExpr>, expr:TypedExpr, source:RailsViewHelperSource, active:Array<String>):TypedExpr {
		if (rejectRecursion(helper, active, expr.pos)) {
			return expr;
		}
		var bindings:Array<TypedExpr> = [];
		var replacements:Map<Int, TypedExpr> = [];
		// From the last argument back: a later argument with an effect can change a local that an earlier one reads.
		var index = helper.args.length - 1;
		while (index >= 0) {
			var argument = helper.args[index].tvar;
			var value = values[index];
			if (argument == null) {
				bindings.unshift(value);
			} else if (canRepeat(value, argument.t, bindings.length == 0) && !writes(helper.body, argument)) {
				replacements.set(argument.id, value);
			} else {
				var local = localFor(argument);
				bindings.unshift({expr: TVar(local, value), pos: value.pos, t: argument.t});
				replacements.set(argument.id, {expr: TLocal(local), pos: value.pos, t: argument.t});
			}
			index--;
		}
		var body = bodyOf(helper, replacements, source, active);
		return bindings.length == 0 ? {expr: TParenthesis(body), pos: expr.pos, t: expr.t} : {
			expr: TBlock(bindings.concat([body])),
			pos: expr.pos,
			t: expr.t
		};
	}

	static function functionValue(helper:RailsTemplateHelper, expr:TypedExpr, source:RailsViewHelperSource, active:Array<String>):TypedExpr {
		if (rejectRecursion(helper, active, expr.pos)) {
			return expr;
		}
		var replacements:Map<Int, TypedExpr> = [];
		var args:Array<{v:TVar, value:Null<TypedExpr>}> = [];
		for (arg in helper.args) {
			var argument = arg.tvar;
			if (argument != null) {
				var local = localFor(argument);
				args.push({v: local, value: null});
				replacements.set(argument.id, {expr: TLocal(local), pos: expr.pos, t: argument.t});
			}
		}
		var body = bodyOf(helper, replacements, source, active);
		return {
			expr: TFunction({args: args, t: helper.ret, expr: {expr: TReturn(body), pos: body.pos, t: body.t}}),
			pos: expr.pos,
			t: expr.t
		};
	}

	static function bodyOf(helper:RailsTemplateHelper, replacements:Map<Int, TypedExpr>, source:RailsViewHelperSource, active:Array<String>):TypedExpr {
		// The body is changed before the arguments go in, so a helper call inside an argument is not a recursion.
		var body = inlined(helper.body, source, active.concat([helper.owner + "." + helper.field.name]));
		return replaced(body, replacements);
	}

	static function replaced(expr:TypedExpr, replacements:Map<Int, TypedExpr>):TypedExpr {
		return switch (expr.expr) {
			case TLocal(local) if (replacements.exists(local.id)): replacements.get(local.id);
			case _: TypedExprTools.map(expr, child -> replaced(child, replacements));
		}
	}

	static function readsViewClass(expr:TypedExpr, source:RailsViewHelperSource):Bool {
		if (helperOf(expr, source) != null || literalOf(expr) != null) {
			return true;
		}
		var found = false;
		TypedExprTools.iter(expr, child -> found = found || readsViewClass(child, source));
		return found;
	}

	/** The literal that a static field of a view class holds, or null. **/
	static function literalOf(expr:TypedExpr):Null<TypedExpr> {
		return switch (expr.expr) {
			case TField(_, FStatic(owner, _.get() => field)) if (owner.get()
				.meta.has(":railsTemplate")): var value = field.expr(); value != null && unwrapTypedExpr(value).expr.match(TConst(_)) ? value : null;
			case _: null;
		}
	}

	static function helperOf(expr:TypedExpr, source:RailsViewHelperSource):Null<RailsTemplateHelper> {
		return switch (expr.expr) {
			case TField(_, FStatic(owner, field)): source.find(owner.get(), field.get());
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): helperOf(inner, source);
			case _: null;
		}
	}

	/**
		A literal, or with `reads` a plain read of a local, that has the type of
		the argument, so the body lowers it in the same way.
	**/
	static function canRepeat(value:TypedExpr, argument:Type, reads:Bool):Bool {
		var plain = switch (value.expr) {
			case TConst(TNull): false;
			case TConst(_): true;
			case TLocal(_) | TField({expr: TLocal(_)}, FAnon(_)): reads;
			case _: false;
		}
		return plain && TypeTools.toString(value.t) == TypeTools.toString(argument);
	}

	static function writes(expr:TypedExpr, local:TVar):Bool {
		return switch (expr.expr) {
			case TBinop(OpAssign | OpAssignOp(_), {expr: TLocal(target)}, _) if (target.id == local.id): true;
			case TUnop(OpIncrement | OpDecrement, _, {expr: TLocal(target)}) if (target.id == local.id): true;
			case _:
				var found = false;
				TypedExprTools.iter(expr, child -> found = found || writes(child, local));
				found;
		}
	}

	/** A new local for one use of a helper, because two uses can be active at the same time: `add(1, add(2, 3))`. **/
	static function localFor(argument:TVar):TVar {
		return {
			id: --lastLocalId,
			name: argument.name,
			t: argument.t,
			capture: argument.capture,
			extra: argument.extra,
			meta: argument.meta,
			isStatic: false
		};
	}
}
#end
