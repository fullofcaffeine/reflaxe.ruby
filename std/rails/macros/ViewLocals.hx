package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.macros.TypingWarnings;
import reflaxe.macros.UserCode;
import reflaxe.macros.UserCode.UserCodeError;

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
	The typed code of one view, for the time of one check. Each function body
	is read at most once.

	Why: `ClassField.expr()` and `Ref.get()` encode the whole tree again for
	each call in the macro interpreter. A view calls its helpers many times and
	declares several locals, so a check that read the bodies again for each
	call and each local spent almost all its time there.

	Contract: an instance belongs to one call of a public function of
	`ViewLocals` and is not kept, so it never holds code of an earlier compile.
**/
private class ViewCode {
	/** The function of the method that `@:railsTemplateAst` names, or null. **/
	public final render:Null<TFunc>;

	final view:ClassType;
	final path:String;
	final functionOf:ClassField->Null<TFunc>;
	final helpers:Map<String, Null<TFunc>> = [];

	/** `functionOf` reads the function of a method of `view`; null reads it from the field. **/
	public function new(view:ClassType, renderMethod:Null<ClassField>, ?functionOf:ClassField->Null<TFunc>) {
		this.view = view;
		this.functionOf = functionOf ?? readFunction;
		path = view.pack.concat([view.name]).join(".");
		render = renderMethod == null ? null : this.functionOf(renderMethod);
	}

	static function readFunction(field:ClassField):Null<TFunc> {
		return switch (UserCode.body(field)?.expr) {
			case TFunction(func): func;
			case _: null;
		};
	}

	/** True when `owner` is the view: a call of one of its static methods is a helper call. **/
	public function isOwner(owner:Ref<ClassType>):Bool {
		// The printed path is cheap and differs for almost every other class.
		// Two externs can print the same path, so the declaration decides.
		if (owner.toString() != path) {
			return false;
		}
		var type = owner.get();
		return type.module == view.module && type.name == view.name;
	}

	/** The function of a helper of this view, or null when the helper has no body. **/
	public function helper(ref:Ref<ClassField>):Null<TFunc> {
		// Two methods with one `@:native` name have the same field name, so
		// the position is part of the key. `get()` does not read the body.
		var field = ref.get();
		var key = field.name + " " + Context.getPosInfos(field.pos).min;
		if (helpers.exists(key)) {
			return helpers.get(key);
		}
		var func = functionOf(field);
		helpers.set(key, func);
		return func;
	}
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

	/** The define that makes an undeclared local of a render macro a compile error. **/
	public static inline final STRICT_UNDECLARED_LOCALS_DEFINE = "reflaxe_ruby_strict_undeclared_locals";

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
			TypingWarnings.warn(message + " Define " + STRICT_COMPONENT_LOCALS_DEFINE + " to make this an error.", pos);
		}
	}

	/**
		Reports the locals that a render of a whole template passes and the view
		does not declare. `actual` has already unified with `contract`, so the
		declared locals are right.

		Rails ignores such a local, and `renderTemplate`, `mailHtml`, `mailText`,
		and `mailMultipart` accepted it in 1.x, so this is a warning. The Turbo and
		partial APIs have always rejected it. Rails gives the same locals to the
		layout, so a local that the view class `layout` declares is in use. A
		contract that is not an object type, such as the one of an untyped
		`Template.existing(...)`, declares nothing to compare with.
	**/
	public static function checkUndeclaredLocals(context:String, contract:Type, actual:Type, pos:Position, ?layout:ClassType):Void {
		var names = undeclared(contract, actual);
		if (layout != null) {
			names = [for (name in names) if (!localNames(renderMethod(layout)).contains(name)) name];
		}
		if (names.length == 0) {
			return;
		}
		var message = TemplateDiagnostics.undeclaredLocals(context, names);
		if (Context.defined(STRICT_UNDECLARED_LOCALS_DEFINE)) {
			Context.error(message, pos);
		} else {
			TypingWarnings.warn(message
				+ " This becomes a compile error in the next major release; define "
				+ STRICT_UNDECLARED_LOCALS_DEFINE
				+ " to make it an error now.",
				pos);
		}
	}

	static function undeclared(contract:Type, actual:Type):Array<String> {
		return switch [Context.follow(contract), Context.follow(actual)] {
			case [TAnonymous(_.get().fields => declared), TAnonymous(_.get().fields => passed)]:
				[
					for (field in passed)
						if (!Lambda.exists(declared, other -> other.name == field.name)) field.name
				];
			case _: [];
		}
	}

	/** The locals argument of a render macro. Haxe gives a macro the argument `{}` as an empty block, not as an empty object. **/
	public static function objectLiteral(locals:Expr):Expr {
		return locals.expr.match(EBlock([])) ? {expr: EObjectDecl([]), pos: locals.pos} : locals;
	}

	/** True when a render can pass no locals: the view declares none, or only optional ones. **/
	public static function acceptsNoLocals(template:Expr):Bool {
		return switch (Context.follow(UserCode.typeof(template))) {
			case TInst(_, [Context.follow(_) => TAnonymous(_.get().fields => declared)]): Lambda.foreach(declared, field -> field.meta.has(":optional"));
			case _: false;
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
		For each Rails local of `view`, in declaration order, a field that every
		render reads from it with a method call, written as in the view
		(`user.name`). A local for which no such read is certain has no entry. A
		Rails local that is a Ruby Hash fails at that call.

		`isMethodCall` answers whether the Ruby compiler writes the field access
		as a method call; it writes some structures as a Hash index.
		`functionOf` returns the function of a method of `view`, so that the
		caller can share a body that it reads anyway.
	**/
	public static function fieldsReadOnEveryRender(view:ClassType, isMethodCall:(TypedExpr, FieldAccess) -> Bool,
			functionOf:ClassField->Null<TFunc>):Array<{name:String, read:String}> {
		var reads = [];
		var method = renderMethod(view);
		var code = new ViewCode(view, method, functionOf);
		for (name in localNames(method)) {
			var read = fieldReadOnEveryRender(code, name, isMethodCall);
			if (read != null) {
				reads.push({name: name, read: read});
			}
		}
		return reads;
	}

	static function fieldReadOnEveryRender(code:ViewCode, name:String, isMethodCall:(TypedExpr, FieldAccess) -> Bool):Null<String> {
		var found:Null<String> = null;
		function readsFieldOf(isBase:TypedExpr->Bool, depth:Int):TemplateRead {
			return {
				erbOnly: true,
				matches: expr -> switch (expr.expr) {
					case TField(target, access = FAnon(_.get().name => field) | FDynamic(field)) if (isBase(unwrap(target)) && isMethodCall(target, access)):
						found = name + "." + field;
						true;
					// The compiler writes the local where the helper reads its parameter.
					case TCall({expr: TField(_, FStatic(owner, helper))}, args) if (depth < MAX_HELPER_DEPTH && code.isOwner(owner)): var func = code.helper(helper); func != null && Lambda.exists([for (index in 0...args.length) index],
							index -> index < func.args.length
								&& isBase(unwrap(args[index]))
								&& alwaysReads(code, func.expr, readsFieldOf(expr -> isVariable(expr, func.args[index].v.id), depth + 1), depth + 1));
					case _: false;
				}
			};
		}
		return code.render != null
			&& alwaysReads(code, code.render.expr, readsFieldOf(expr -> isRailsLocal(expr, name), 0), 1) ? found : null;
	}

	/** The names of the Rails locals that a view with the render method `method` declares. **/
	static function localNames(method:Null<ClassField>):Array<String> {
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
		return try UserCode.typeof(expr) catch (_:UserCodeError) null;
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
		var code = new ViewCode(view, renderMethod(view));
		if (code.render == null) {
			return false;
		}
		return switch [Context.follow(contract), Context.follow(actual)] {
			case [TAnonymous(_.get().fields => declared), TAnonymous(_.get().fields => passed)]:
				Lambda.exists(declared,
					field -> !field.meta.has(":optional")
						&& !Lambda.exists(passed, other -> other.name == field.name)
						&& alwaysReads(code, code.render.expr, {
							matches: expr -> isRailsLocal(expr, field.name),
							erbOnly: false
						}, 1));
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
	static function alwaysReads(code:ViewCode, expr:Null<TypedExpr>, read:TemplateRead, depth:Int):Bool {
		if (expr == null) {
			return false;
		}
		if (read.matches(expr)) {
			return true;
		}
		var reads = inner -> alwaysReads(code, inner, read, depth);
		return switch (expr.expr) {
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
			case TCall({expr: TField(_, FStatic(owner, helper))}, args) if (code.isOwner(owner)):
				helperAlwaysReads(code, helper, args, read, depth);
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
	static function helperAlwaysReads(code:ViewCode, helper:Ref<ClassField>, args:Array<TypedExpr>, read:TemplateRead, depth:Int):Bool {
		var func = depth < MAX_HELPER_DEPTH ? code.helper(helper) : null;
		if (func == null) {
			return false;
		}
		for (index in 0...args.length) {
			if (index < func.args.length
				&& alwaysReads(code, args[index], read, depth)
				&& alwaysReads(code, func.expr, {matches: expr -> isVariable(expr, func.args[index].v.id), erbOnly: read.erbOnly}, depth + 1)) {
				return true;
			}
		}
		return false;
	}

	static function isVariable(expr:TypedExpr, id:Int):Bool {
		return switch (expr.expr) {
			case TLocal(variable): variable.id == id;
			case _: false;
		}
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
