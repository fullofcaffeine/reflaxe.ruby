package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fieldAccessRawName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.naming.RubyNaming;

/** One static function of a view class, as the template printer inlines it. **/
typedef RailsTemplateHelper = {
	owner:String,
	field:ClassField,
	args:Array<Null<TVar>>,
	// For each argument: what replaces null, or null for no default value.
	defaults:Array<Null<TypedExpr>>,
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
	class has no Ruby constant either, so its initial value takes its place.

	The static helpers of another view class are used in the same way
	(`ofOtherView`). When the printer cannot write an argument where the body
	reads it, because it has an effect and must run once, the whole call goes to
	the ordinary compiler (`runsInPlace`).
**/
class RailsViewHelperInlining {
	/** Ids of the locals that this module makes. Haxe uses positive ids. **/
	static var lastLocalId = 0;

	/** The helper that the static function `field` of the view class `owner` declares, or null when it returns nothing. **/
	public static function helper(owner:String, field:ClassField, args:Array<Null<TVar>>, code:TypedExpr, ret:Type):Null<RailsTemplateHelper> {
		var returned = RailsTemplateStatementPolicy.helperReturn(code);
		var body = RailsTemplateSinkPolicy.checked(returned.body);
		return body == null ? null : {
			owner: owner,
			field: field,
			args: args,
			defaults: switch (field.expr()?.expr) {
				case TFunction(fn): [for (arg in fn.args) arg.value];
				case _: [];
			},
			body: body,
			droppedStatement: returned.statement,
			ret: ret
		};
	}

	/** A static helper of another view class that gives a scalar value, or null. That class has no Ruby constant, so a call of it raised NameError in 1.x. **/
	public static function ofOtherView(owner:ClassType, field:ClassField):Null<RailsTemplateHelper> {
		if (owner.isExtern
			|| !owner.meta.has(":railsTemplate")
			|| !field.kind.match(FMethod(_))
			|| field.meta.has(":rubyExternStub")) {
			return null;
		}
		var code = field.expr();
		return code == null ? null : switch (unwrapTypedExpr(code).expr) {
			case TFunction(fn): var found = helper(owner.pack.concat([owner.name]).join("."), field, [for (arg in fn.args) arg.v], fn.expr,
					fn.t); found != null && returnsScalar(found) ? found : null;
			case _: null;
		}
	}

	/**
		The arguments of a call of `helper` as the body sees them.

		Haxe uses the default value of an argument when the call leaves the
		argument out and when it passes null. A call that leaves out an argument
		without a default value passes null. An inlined body has no parameter list
		that could do this, so the value itself does it: `value == null ? 5 :
		value`. A value that cannot be null stays as it is. A value that is more
		than a read of a variable gets a local first, so it runs once.
	**/
	public static function withDefaults(helper:RailsTemplateHelper, params:Array<TypedExpr>, pos:Position):Array<TypedExpr> {
		var values = params.copy();
		var optional = switch (TypeTools.follow(helper.field.type)) {
			case TFun(args, _): [for (arg in args) arg.opt];
			case _: [];
		}
		while (values.length < helper.args.length && optional[values.length] == true) {
			values.push({expr: TConst(TNull), pos: pos, t: helper.args[values.length]?.t ?? helper.ret});
		}
		return [
			for (index => value in values) {
				var fallback = helper.defaults[index];
				var argument = helper.args[index];
				fallback == null
			|| argument == null || fallback.expr.match(TConst(TNull)) ? value : withDefault(value, fallback, argument);
			}
		];
	}

	static function withDefault(value:TypedExpr, fallback:TypedExpr, argument:TVar):TypedExpr {
		if (unwrapTypedExpr(value).expr.match(TConst(TNull))) {
			return fallback;
		}
		if (!RailsViewNullability.canBeNull(value)) {
			return value;
		}
		function choose(read:TypedExpr):TypedExpr {
			var isNull = {expr: TBinop(OpEq, read, {expr: TConst(TNull), pos: value.pos, t: read.t}), pos: value.pos, t: Context.getType("Bool")};
			return {expr: TIf(isNull, fallback, read), pos: value.pos, t: argument.t};
		}
		if (RailsViewNullability.isVariableRead(value)) {
			return choose(value);
		}
		var local = localFor(argument);
		return {
			expr: TBlock([
				{expr: TVar(local, value), pos: value.pos, t: Context.getType("Void")},
				choose({expr: TLocal(local), pos: value.pos, t: argument.t})
			]),
			pos: value.pos,
			t: argument.t
		};
	}

	/**
		True when the printer can write the arguments `params` in the places where
		the body of `helper` reads them, and each one still runs once and in the
		order of Haxe.

		Most calls pass values without an effect, and those can be written more
		than once. These need the ordinary compiler, which gives an argument a
		local: a body that changes a value, an argument with an effect that the
		body reads twice, perhaps never, or in another order, and a body with such
		a call. Nothing here knows what a function of the application does, so its
		call counts as an effect. `active` stops the walk in a helper that calls itself, which is an
		error of its own.
	**/
	public static function runsInPlace(helper:RailsTemplateHelper, params:Array<TypedExpr>,
			find:(owner:ClassType, field:ClassField) -> Null<RailsTemplateHelper>, ?active:Array<String>):Bool {
		var name = helper.owner + "." + helper.field.name;
		var inside = (active ?? []).concat([name]);
		if (active != null && active.contains(name)) {
			return true;
		}
		var effects = [
			for (param in params)
				RailsTemplateEffects.hasEffect(param) || callsApplication(param, find, inside)
		];
		var hasEffects = effects.contains(true);
		// Markup has conditions and loops as data, so its reads have no fixed order.
		if (hasEffects && !returnsScalar(helper)) {
			return false;
		}
		var inPlace = true;
		var reads:Array<{index:Int, always:Bool}> = [];
		function visit(expr:TypedExpr, always:Bool):Void {
			if (RailsTemplateEffects.changesState(expr)) {
				inPlace = false;
			}
			switch (expr.expr) {
				case TLocal(local):
					for (index in 0...helper.args.length) {
						if (helper.args[index]?.id == local.id && !unwrapTypedExpr(params[index]).expr.match(TConst(_))) {
							reads.push({index: index, always: always});
						}
					}
				case TCall({expr: TField(_, FStatic(owner, field))}, values) if (find(owner.get(), field.get()) != null):
					var called = find(owner.get(), field.get());
					inPlace = inPlace && runsInPlace(called, withDefaults(called, values, expr.pos), find, inside);
					for (value in values) {
						visit(value, false);
					}
				case TIf(first, _, _) | TBinop(OpBoolAnd | OpBoolOr | OpNullCoal, first, _):
					visit(first, always);
					TypedExprTools.iter(expr, part -> if (part != first) visit(part, false));
				case TFunction(_) | TFor(_, _, _) | TWhile(_, _, _) | TSwitch(_, _, _) | TTry(_, _):
					TypedExprTools.iter(expr, part -> visit(part, false));
				case _:
					TypedExprTools.iter(expr, part -> visit(part, always));
			}
		}
		visit(helper.body, true);
		if (!inPlace || !hasEffects) {
			return inPlace;
		}
		for (index in 0...params.length) {
			if (!effects[index]) {
				continue;
			}
			var places = [for (place in 0...reads.length) if (reads[place].index == index) place];
			if (places.length != 1 || !reads[places[0]].always) {
				return false;
			}
			for (place in 0...reads.length) {
				if (reads[place].index != index && (reads[place].index < index) != (place < places[0])) {
					return false;
				}
			}
		}
		return true;
	}

	/**
		True when `expr` calls a function that the application wrote in Haxe, itself
		or through a view-local helper. Such a function can change a value. The
		functions of Haxe, RubyHx, and RailsHx that do are in `RailsTemplateEffects`.
	**/
	static function callsApplication(expr:TypedExpr, find:(owner:ClassType, field:ClassField) -> Null<RailsTemplateHelper>, active:Array<String>):Bool {
		var calls = switch (expr.expr) {
			case TCall({expr: TField(_, FStatic(_.get() => owner, field) | FInstance(_.get() => owner, _, field))}, _):
				var helper = find(owner, field.get());
				var name = helper == null ? null : helper.owner + "." + helper.field.name;
				helper == null ? !owner.isExtern
				&& !field.get().meta.has(":rubyExternStub")
				&& !isLibrary(owner) : !active.contains(name) && callsApplication(helper.body, find, active.concat([name]));
			case _: false;
		}
		if (!calls) {
			TypedExprTools.iter(expr, part -> calls = calls || callsApplication(part, find, active));
		}
		return calls;
	}

	/** True for a class of the Haxe std, RubyHx, or RailsHx. **/
	static function isLibrary(owner:ClassType):Bool {
		return owner.pack.length == 0 ? [
			"Array",
			"Date",
			"DateTools",
			"EReg",
			"Lambda",
			"Math",
			"Reflect",
			"Std",
			"String",
			"StringTools",
			"Type",
			"Xml"
		].contains(owner.name) : ["haxe", "ruby", "rails"].contains(owner.pack[0]);
	}

	/** A name for the ERB local that holds `argument` of a markup helper. It differs from every name in `used`. **/
	public static function erbLocalName(argument:TVar, used:Array<String>):String {
		var base = RubyNaming.toLocalName(argument.name) + "_value";
		var name = base;
		var next = 2;
		while (used.contains(name)) {
			name = base + "_" + next++;
		}
		return name;
	}

	/** `expr` with each use of a view-local helper and of a static field of a view class replaced, or `expr` itself when it has none. `active` names the helpers whose bodies are being inlined. **/
	public static function inlined(expr:TypedExpr, source:RailsViewHelperSource, active:Array<String>):TypedExpr {
		if (!readsViewClass(expr, source)) {
			return expr;
		}
		return switch (expr.expr) {
			case TCall(callee, params) if (helperOf(callee, source) != null):
				var helper = helperOf(callee, source);
				var values = [
					for (param in withDefaults(helper, params, expr.pos))
						inlined(param, source, active)
				];
				source.check(helper, values.length, expr.pos) ? call(helper, values, expr, source, active) : expr;
			// The helper as a function value: `names.map(label)`.
			case TField(_, _) if (helperOf(expr, source) != null):
				var helper = helperOf(expr, source);
				source.check(helper, helper.args.length, expr.pos) ? functionValue(helper, expr, source, active) : expr;
			case TField(_, _) if (valueOf(expr) != null):
				var name = staticName(expr);
				var value = valueOf(expr);
				// A field whose value reads the field itself has no value to write.
				active.contains(name) ? value : inlined(value, source, active.concat([name]));
			// A change of a static field keeps the name, which Ruby does not have: a new copy of the value would hide the change.
			case TBinop(OpAssign | OpAssignOp(_), _, _) | TUnop(OpIncrement | OpDecrement, _, _) | TCall(_, _)
				if (isViewStatic(RailsTemplateEffects.changedTarget(expr))):
				var isTarget = true;
				TypedExprTools.map(expr, child -> {
					var part = isTarget ? child : inlined(child, source, active);
					isTarget = false;
					part;
				});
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
			var argument = helper.args[index];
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
		for (index => argument in helper.args) {
			if (argument != null) {
				var local = localFor(argument);
				args.push({v: local, value: helper.defaults[index]});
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
		if (helperOf(expr, source) != null || valueOf(expr) != null) {
			return true;
		}
		var found = false;
		TypedExprTools.iter(expr, child -> found = found || readsViewClass(child, source));
		return found;
	}

	/**
		The initial value of a static field of a view class, or of a field of the
		structure that it holds (`CONFIG.size`), or null.

		Two kinds of value stay a read of the missing constant, so Rails reports
		them: a value with an effect, because each read would run it again, and a
		whole structure, because a template reads the fields of a structure as
		Ruby methods, and a Ruby Hash has another `size`.
	**/
	static function valueOf(expr:TypedExpr):Null<TypedExpr> {
		var value = initialValue(expr);
		return value == null || RailsTemplateEffects.hasEffect(value) || hasStructure(value) ? null : value;
	}

	static function initialValue(expr:TypedExpr):Null<TypedExpr> {
		return switch (expr.expr) {
			case TField(_, FStatic(_, _.get() => field)) if (isViewStatic(expr)):
				field.expr();
			case TField(target, FAnon(field)):
				var owner = initialValue(unwrapTypedExpr(target));
				switch (owner == null ? null : unwrapTypedExpr(owner).expr) {
					case TObjectDecl(fields): Lambda.find(fields, candidate -> candidate.name == field.get().name)?.expr;
					case _: null;
				}
			case _: null;
		}
	}

	static function hasStructure(expr:TypedExpr):Bool {
		var found = expr.expr.match(TObjectDecl(_));
		TypedExprTools.iter(expr, part -> found = found || hasStructure(part));
		return found;
	}

	/** True when only the whole expression has a value in a template: a field of the structure in a static field, or a change of a static field. **/
	public static function isStaticUse(expr:TypedExpr):Bool {
		return isViewStatic(RailsTemplateEffects.changedTarget(expr)) || (expr.expr.match(TField(_, FAnon(_))) && valueOf(expr) != null);
	}

	/** True for a variable that a view class declares as static. **/
	static function isViewStatic(expr:Null<TypedExpr>):Bool {
		return expr != null && switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FStatic(owner, field)): field.get().kind.match(FVar(_, _)) && owner.get().meta.has(":railsTemplate");
			case _: false;
		}}

	/** `Owner.FIELD` or `Owner.FIELD.part`. **/
	static function staticName(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FStatic(owner, field)): owner.toString() + "." + field.toString();
			case TField(target, access): staticName(target) + "." + fieldAccessRawName(access);
			case _: "";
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
