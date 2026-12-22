package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

/**
	A read that `ViewLocals` looks for in a template body. With `erbOnly`, a
	read inside an object literal or a block does not count: the ordinary
	compiler lowers those forms, and it reads the field of a Hash correctly.
**/
private typedef TemplateRead = {
	final matches:TypedExpr->Bool;
	final erbOnly:Bool;
}

/**
	The locals contract of a RailsHx-owned view, for the macros that build a
	typed reference to it: `Template.of`, `Component.of`, and the
	`<component>` tag.

	`contractOf` reads the contract from the view and `bind` puts it in the type
	of the reference, so both references get their type in one way.

	`Template.of` has rejected every mismatch since it gained its contract.
	`Component.of` accepted any locals in 1.x, and Rails renders some of those
	calls correctly. `checkComponentLocals` therefore stops the compile only
	when it can prove that Rails fails: the call omits a local that the view
	reads on every render. Any other mismatch is a warning, and an error under
	`-D reflaxe_ruby_strict_component_locals`.
**/
class ViewLocals {
	/** The define that makes every component locals mismatch a compile error. **/
	public static inline final STRICT_COMPONENT_LOCALS_DEFINE = "reflaxe_ruby_strict_component_locals";

	/** Helpers that call each other cannot be followed for ever. **/
	static inline final MAX_HELPER_DEPTH = 8;

	/**
		Locals contract of a RailsHx-owned view, read from the static method that
		`@:railsTemplateAst("method")` names. It follows the rule the Ruby
		compiler uses when it lowers that method to ERB:

		- one parameter named `locals`: its declared type is the locals object;
		- no parameters: the template reads no locals, so the contract is `{}`;
		- other parameters: each one is a Rails local of the same name, so the
		  contract is a structure with one field for each parameter.

		Returns `null` when no contract can be read: a view without
		`@:railsTemplateAst` (for example a raw ERB body), a missing method, or a
		signature that mixes `locals` with other parameters. The caller then
		keeps an unbound reference, and the call site names the type.
	**/
	public static function contractOf(view:ClassType):Null<Type> {
		var method = renderMethod(view);
		if (method == null) {
			return null;
		}
		// `follow` resolves the lazy field type only. It does not look inside
		// the function type, so a locals typedef keeps its name in diagnostics.
		var args = switch (Context.follow(method.type)) {
			case TFun(args, _): args;
			case _: return null;
		}
		if (args.length == 1 && args[0].name == "locals") {
			return args[0].t;
		}
		var fields:Array<Field> = [];
		for (arg in args) {
			var argType = arg.name == "locals" ? null : Context.toComplexType(arg.t);
			if (argType == null) {
				return null;
			}
			fields.push({
				name: arg.name,
				pos: method.pos,
				kind: FVar(argType),
				meta: arg.opt ? [{name: ":optional", pos: method.pos}] : []
			});
		}
		return Context.resolveType(TAnonymous(fields), method.pos);
	}

	/**
		Types `reference`, a call to the generic `Template.named` or
		`Component.named`, and binds its `TLocals` to `contract`.

		Why a typed expression: typing the call leaves `TLocals` as an unbound
		monomorph. Unifying that monomorph with the view's locals type binds it,
		and `storeTypedExpr` hands the already-typed call back to the typer. The
		call the Ruby compiler sees is the same `named(...)` call as before; only
		its static type changes.
	**/
	public static function bind(reference:Expr, contract:Type, view:ClassType, api:String, pos:Position):Expr {
		var typed = Context.typeExpr(reference);
		switch (typed.t) {
			case TInst(referenceClass, [_]):
				if (!Context.unify(typed.t, TInst(referenceClass, [contract]))) {
					Context.error(api + " could not bind the locals type of " + view.name + ".", pos);
				}
			case _:
		}
		return Context.storeTypedExpr(typed);
	}

	/**
		The locals type that the call site of the current macro expects:
		`Other` in `(Template.of(View) : Template<Other>)`. It is an unbound
		monomorph when the call is an argument of a generic function, and null
		when the call site expects no `rails.action_view.<reference>`.
	**/
	public static function expectedLocals(reference:String):Null<Type> {
		var expected = Context.getExpectedType();
		if (expected == null) {
			return null;
		}
		return switch (Context.follow(expected)) {
			case TInst(_.get() => owner, [locals]) if (owner.pack.join(".") == "rails.action_view" && owner.name == reference):
				locals;
			case _:
				null;
		}
	}

	/** True for the locals type of a reference that no contract or call site has set. **/
	public static function isUnbound(locals:Type):Bool {
		return Context.follow(locals).match(TMono(_));
	}

	/** True when each type has the required fields of the other, with compatible types. **/
	public static function sameContract(left:Type, right:Type):Bool {
		return Context.unify(left, right) && Context.unify(right, left);
	}

	/**
		Reports locals of type `actual` that do not match the contract of a
		component view. An omitted local that the view always reads is an error
		in every mode, because Rails raises `NameError` when it renders.
	**/
	public static function checkComponentLocals(view:ClassType, contract:Type, actual:Type, pos:Position):Void {
		var message = TemplateDiagnostics.localsMismatch("Component.of(" + view.name + ")", contract, actual, "Component");
		if (Context.defined(STRICT_COMPONENT_LOCALS_DEFINE) || omitsLocalReadOnEveryRender(view, contract, actual)) {
			Context.error(message, pos);
		} else {
			Context.warning(message + " Define " + STRICT_COMPONENT_LOCALS_DEFINE + " to make this an error.", pos);
		}
	}

	/**
		Builds the node of `<component component=${...} locals=${...}>` and
		`H.componentRef`.

		For a direct `Component.of(View, slot)` the locals object is typed
		against the contract of the view, as it is with an explicit
		`Component<TLocals>` ascription. When that fails, the mismatch is
		reported and the node keeps the untyped locals of earlier 1.x releases.
		Every other component expression names its own type, so its node is
		unchanged.
	**/
	public static function componentRef(component:Expr, locals:Expr, children:Expr):Expr {
		var pos = Context.currentPos();
		var unchecked = macro @:pos(pos) rails.action_view.HtmlNode.ComponentRef($component, $locals, $children);
		var view = directView(component);
		if (view == null) {
			return unchecked;
		}
		// Typed outside the generic constructor, so `Component.of` binds the contract.
		var typed = Context.typeExpr(component);
		var contract = switch (typed.t) {
			case TInst(_.get() => {pack: ["rails", "action_view"], name: "Component"}, [locals]): locals;
			case _: return unchecked;
		}
		if (isUnbound(contract)) {
			return unchecked;
		}
		var bound = Context.storeTypedExpr(typed);
		if (typeOrNull(macro rails.action_view.HtmlNode.ComponentRef($bound, $locals, [])) == null) {
			var actual = typeOrNull(locals);
			// Null: the locals object has an error of its own, which the typer
			// reports when it types the checked node.
			if (actual != null) {
				checkComponentLocals(view, contract, actual, locals.pos);
				return macro @:pos(pos) rails.action_view.HtmlNode.ComponentRef(($component : rails.action_view.Component<Dynamic>), $locals, $children);
			}
		}
		return macro @:pos(pos) rails.action_view.HtmlNode.ComponentRef($bound, $locals, $children);
	}

	/**
		A field that every render of `view` reads from its local `name` with a
		method call, written as in the view (`user.name`), or null when no such
		read is certain. A Rails local that is a Ruby Hash fails at that call.

		`isMethodCall` answers whether the Ruby compiler writes the field access
		as a method call; it writes some structures as a Hash index.
	**/
	public static function fieldReadOnEveryRender(view:ClassType, name:String, isMethodCall:(TypedExpr, FieldAccess) -> Bool):Null<String> {
		var render = renderMethod(view)?.expr();
		var found:Null<String> = null;
		function readsFieldOf(isBase:TypedExpr->Bool, depth:Int):TemplateRead {
			return {
				erbOnly: true,
				matches: expr -> switch (expr.expr) {
					case TField(target, access = FAnon(_.get().name => field) | FDynamic(field)) if (isBase(unwrap(target)) && isMethodCall(target, access)):
						found = name + "." + field;
						true;
					// The compiler writes the local where the helper reads its parameter.
					case TCall({expr: TField(_, FStatic(owner, helper))}, args) if (depth < MAX_HELPER_DEPTH && isSameClass(owner.get(), view)):
						switch (helper.get().expr()?.expr) {
							case TFunction(func):
								Lambda.exists([for (index in 0...args.length) index],
									index -> index < func.args.length
										&& isBase(unwrap(args[index]))
										&& alwaysReads(view, func.expr, readsFieldOf(expr -> isVariable(expr, func.args[index].v.id), depth + 1), depth + 1));
							case _: false;
						}
					case _: false;
				}
			};
		}
		return render != null && alwaysReads(view, render, readsFieldOf(expr -> isRailsLocal(expr, name), 0), 0) ? found : null;
	}

	/** The names of the Rails locals that `view` declares. **/
	public static function localNames(view:ClassType):Array<String> {
		var method = renderMethod(view);
		return switch (method == null ? null : Context.follow(method.type)) {
			case TFun([{name: "locals", t: Context.follow(_) => TAnonymous(_.get().fields => fields)}], _): [for (field in fields) field.name];
			case TFun(args, _): [for (arg in args) arg.name];
			case _: [];
		}
	}

	static function unwrap(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): unwrap(inner);
			case _: expr;
		}
	}

	static function typeOrNull(expr:Expr):Null<Type> {
		return try Context.typeof(expr) catch (_:haxe.macro.Expr.Error) null;
	}

	/** The view of a `Component.of(View, slot)` call that has no ascription around it. **/
	static function directView(component:Expr):Null<ClassType> {
		return switch (component.expr) {
			case EParenthesis(inner): directView(inner);
			case ECall({expr: EField(_, "of")}, [view, _]):
				switch (Context.typeExpr(view).expr) {
					case TTypeExpr(TClassDecl(classRef)): classRef.get();
					case _: null;
				}
			case _: null;
		}
	}

	static function omitsLocalReadOnEveryRender(view:ClassType, contract:Type, actual:Type):Bool {
		var method = renderMethod(view);
		var render = method == null ? null : method.expr();
		if (render == null) {
			return false;
		}
		return switch [Context.follow(contract), Context.follow(actual)] {
			case [TAnonymous(_.get().fields => declared), TAnonymous(_.get().fields => passed)]:
				Lambda.exists(declared,
					field -> !field.meta.has(":optional")
						&& !Lambda.exists(passed, other -> other.name == field.name)
						&& alwaysReads(view, render, {
							matches: expr -> isRailsLocal(expr, field.name),
							erbOnly: false
						}, 0));
			case _: false;
		}
	}

	/** Matches `locals.name`, or the parameter `name` of a render method without a `locals` object. **/
	static function isRailsLocal(expr:TypedExpr, name:String):Bool {
		return switch (expr.expr) {
			case TField({expr: TLocal({name: "locals"})}, FAnon(_.get().name => field)): field == name;
			case TLocal(variable): variable.name == name;
			case _: false;
		}
	}

	/**
		True when each evaluation of `expr` evaluates a node that `read` matches.

		The answer must be a proof, because it makes a compile error. A read in
		one branch of a condition, in a loop body, or in a function is therefore
		not enough, and neither is an expression that has no case here. A call to
		a view-local helper is followed, because the Ruby compiler writes the
		argument where the helper reads its parameter.
	**/
	static function alwaysReads(view:ClassType, expr:Null<TypedExpr>, read:TemplateRead, depth:Int):Bool {
		if (expr == null) {
			return false;
		}
		if (read.matches(expr)) {
			return true;
		}
		var reads = inner -> alwaysReads(view, inner, read, depth);
		return switch (expr.expr) {
			case TFunction(func) if (depth == 0): alwaysReads(view, func.expr, read, 1);
			case TReturn(value): reads(value);
			// A template body and a helper body are one `return`; see
			// `reflaxe.ruby.rails.RailsTemplateStatementPolicy`.
			case TBlock([value]) if (!read.erbOnly || value.expr.match(TReturn(_))): reads(value);
			case TIf(condition, whenTrue, whenFalse): reads(condition) || (reads(whenTrue) && reads(whenFalse));
			case TCall({expr: TField(_, FEnum(_, {name: "If"}))}, [condition, whenTrue, whenFalse]): reads(condition) || (reads(whenTrue) && reads(whenFalse));
			case TCall({expr: TField(_, FEnum(_, {name: "For"}))}, args): reads(args[0]);
			case TCall({expr: TField(_, FEnum(_, {name: "Partial"}))}, [_, {expr: TObjectDecl(fields)}]):
				Lambda.exists(fields, field -> reads(field.expr));
			// The value of the slot local is not emitted, so only the children count.
			case TCall({expr: TField(_, FEnum(_, {name: "Component" | "ComponentRef"}))}, args): reads(args[args.length - 1]);
			case TCall({expr: TField(_, FStatic(owner, helper))}, args) if (isSameClass(owner.get(), view)):
				helperAlwaysReads(view, helper.get(), args, read, depth);
			case TBinop(OpBoolAnd | OpBoolOr | OpNullCoal, left, _):
				reads(left);
			case TCall(_, _) | TBinop(_, _, _) | TUnop(_, _, _) | TField(_, _) | TArray(_, _) | TArrayDecl(_) | TParenthesis(_) | TMeta(_, _) | TCast(_, _):
				var found = false;
				TypedExprTools.iter(expr, inner -> found = found || reads(inner));
				found;
			case TObjectDecl(fields) if (!read.erbOnly): Lambda.exists(fields, field -> reads(field.expr));
			case _: false;
		}
	}

	/** True when the helper always reads a parameter whose argument always reads a match. **/
	static function helperAlwaysReads(view:ClassType, helper:ClassField, args:Array<TypedExpr>, read:TemplateRead, depth:Int):Bool {
		var body = depth < MAX_HELPER_DEPTH ? helper.expr() : null;
		if (body == null) {
			return false;
		}
		return switch (body.expr) {
			case TFunction(func):
				for (index in 0...args.length) {
					if (index < func.args.length
						&& alwaysReads(view, args[index], read, depth)
						&& alwaysReads(view, func.expr, {matches: expr -> isVariable(expr, func.args[index].v.id), erbOnly: read.erbOnly}, depth + 1)) {
						return true;
					}
				}
				false;
			case _: false;
		}
	}

	static function isVariable(expr:TypedExpr, id:Int):Bool {
		return switch (expr.expr) {
			case TLocal(variable): variable.id == id;
			case _: false;
		}
	}

	static function isSameClass(left:ClassType, right:ClassType):Bool {
		return left.module == right.module && left.name == right.name;
	}

	static function renderMethod(view:ClassType):Null<ClassField> {
		var entries = view.meta.extract(":railsTemplateAst");
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length == 0) {
			return null;
		}
		return switch (entries[0].params[0].expr) {
			case EConst(CString(name, _)): Lambda.find(view.statics.get(), field -> field.name == name);
			case _: null;
		}
	}
}
#end
