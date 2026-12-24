package reflaxe.macros;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import rails.macros.RailsDiagnosticCodes;
import sys.FileSystem;
import sys.io.File;

/** A range of characters in one source file. **/
private typedef Place = {
	var file:String;
	var min:Int;
	var max:Int;
}

/** One reported place. `kind` keeps two rules at the same place apart. **/
private typedef Finding = {
	var place:Place;
	var kind:String;
	var message:String;
}

/**
	The opt-in rule `-D reflaxe_ruby_strict_types`: the source of an application
	may not leave the type system. It reports `Dynamic`, `Any`, an unchecked
	`cast`, `untyped`, `Reflect` access by name, and `js.Syntax.code`.

	Why after typing: a type that is only inferred as `Dynamic`, such as the
	result of a library call, is as unchecked as a written one, and only the
	typed program shows it. The check also runs in every compile of a compile
	server, which does not run build macros again for an unchanged module.

	How it knows who wrote the code: the typed program also holds the code of
	macros and of inlined library functions, and Haxe gives much of it the
	position of the call in the source of the user. So a rule that depends on
	what is written also compares the source text at the position. A `cast` that
	a macro generated is at a place where the text is not `cast`.

	What it cannot see is listed in `docs/strict-types.md`. Keep that list true.

	This file is loaded only when the define is set, so the default compile does
	not pay for it.
**/
class StrictTypes {
	public static inline final DEFINE = "reflaxe_ruby_strict_types";
	public static inline final ALLOW_META = ":rubyAllowUntyped";

	/** The functions of `Reflect` that read, write or call by a name that Haxe does not check. **/
	static final REFLECT_ACCESS = [
		"callMethod",
		"deleteField",
		"field",
		"fields",
		"getProperty",
		"hasField",
		"makeVarArgs",
		"setField",
		"setProperty"
	];

	static final REFLECT_TEXT = new EReg("^Reflect\\s*\\.\\s*(" + REFLECT_ACCESS.join("|") + ")\\b", "");

	/** A reason is part of the marker: a reader of the source must see why. **/
	static final ALLOW_BEFORE = ~/@:rubyAllowUntyped\s*(?:\(\s*("(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')\s*\))?\s*$/;

	/** The number of characters before an expression that can hold its marker. **/
	static inline final ALLOW_LOOKBEHIND = 600;

	static var installed = false;

	/** Call it in an initialization macro of a build that has the define. **/
	public static function install():Void {
		// An editor request asks about one file and types only a part of the program.
		if (installed || Context.defined("display")) {
			return;
		}
		installed = true;
		Context.onAfterTyping(types -> new StrictTypes().check(types));
	}

	final sources = new SourceFiles();
	final findings:Array<Finding> = [];
	final keys = new Map<String, Bool>();

	/** The ranges that a marker allows, for the rule that reads text and not expressions. **/
	var allowed:Array<Place> = [];

	/** The local variables whose declaration is reported or allowed, so that each use is not reported again. **/
	var reportedLocals = new Map<Int, Bool>();

	function new() {}

	function check(types:Array<ModuleType>):Void {
		for (type in types) {
			switch (type) {
				case TClassDecl(_.get() => classType):
					checkClass(classType);
				case TEnumDecl(_.get() => enumType):
					if (sources.isApp(placeOf(enumType.pos)) && !allows(enumType.meta)) {
						for (constructor in enumType.constructs) {
							checkDeclaration(constructor.name, constructor.type, constructor.pos, constructor.meta);
						}
					}
				case TTypeDecl(_.get() => alias):
					checkAlias(alias);
				case TAbstract(_.get() => abstractType):
					checkAbstract(abstractType);
			}
		}
		report();
	}

	/** Every finding is an error at its own place, so one compile shows all of them. **/
	function report():Void {
		if (findings.length == 0) {
			return;
		}
		findings.sort((left, right) -> left.place.file == right.place.file ? left.place.min
			- right.place.min : Reflect.compare(left.place.file, right.place.file));
		var last = findings.pop();
		for (finding in findings) {
			Context.reportError(textOf(finding), Context.makePosition(finding.place));
		}
		// The last one also stops the compile, before the generator writes a file.
		Context.fatalError(textOf(last), Context.makePosition(last.place));
	}

	static function textOf(finding:Finding):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.STRICT_TYPES_ESCAPE) + finding.message;
	}

	// ----- Declarations -----

	function checkClass(type:ClassType):Void {
		var place = placeOf(type.pos);
		if (!sources.isApp(place)) {
			return;
		}
		switch (type.kind) {
			// `Class<T>` and similar types of a module or a type parameter have no source of their own.
			case KTypeParameter(_):
				return;
			// The marker of an abstract covers its methods: the abstract is the
			// narrow wrapper that this rule asks for.
			case KAbstractImpl(_.get().meta => meta) if (allows(meta)):
				return;
			case _:
		}
		var parents = type.interfaces.copy();
		if (type.superClass != null) {
			parents.push(type.superClass);
		}
		for (parent in parents) {
			for (param in parent.params) {
				var part = untypedPart(param);
				if (part != null) {
					add(place, "parent", '${type.name} gives ${parent.t.get().name} the type parameter ${show(param)}. $ADVICE_TYPE');
				}
			}
		}
		var fields = type.fields.get().concat(type.statics.get());
		if (type.constructor != null) {
			fields.push(type.constructor.get());
		}
		for (field in fields) {
			checkField(type, field);
		}
	}

	function checkField(owner:ClassType, field:ClassField):Void {
		var place = placeOf(field.pos);
		if (!sources.isApp(place) || field.kind.match(FMethod(MethMacro)) || allows(field.meta)) {
			return;
		}
		allowed = [];
		reportedLocals = new Map();
		var body = field.expr();
		var method = switch (body == null ? null : body.expr) {
			case TFunction(f) if (field.kind.match(FMethod(_))): f;
			case _: null;
		}
		// The type of an inherited member is the choice of the library.
		var written = declares(place, field.name);
		if (written && !inheritsFromLibrary(owner, field.name)) {
			switch (field.kind) {
				case FMethod(_):
					checkSignature(field, place, method);
				case _:
					checkDeclaration(field.name, field.type, field.pos, field.meta);
			}
		}
		if (method != null) {
			visit(method.expr, place, !isVoid(method.t), false);
		} else if (body != null) {
			visit(body, place, true, false);
		}
		if (field.meta.has(":has_untyped")) {
			checkUntypedKeyword(place);
		}
	}

	/** Reports each argument at its name, and the result at the name of the method. **/
	function checkSignature(field:ClassField, place:Place, method:Null<TFunc>):Void {
		var type = field.type;
		while (true) {
			switch (type) {
				case TLazy(resolve):
					type = resolve();
				case TFun(args, result):
					for (index => arg in args) {
						// The implicit first argument of a method of an abstract.
						if (untypedPart(arg.t) == null || arg.name == "this") {
							continue;
						}
						var name = sources.find(place, new EReg("(?<=[(,?\\s])" + EReg.escape(arg.name) + "(?=\\s*[:=,)])", ""));
						add(name ?? nameIn(place, field.name), "type", '${arg.name} has the type ${show(arg.t)}. $ADVICE_TYPE');
						if (method != null) {
							reportedLocals.set(method.args[index].v.id, true);
						}
					}
					if (untypedPart(result) != null) {
						add(nameIn(place, field.name), "type", '${field.name} returns ${show(result)}. $ADVICE_TYPE');
					}
					return;
				case _:
					return;
			}
		}
	}

	/** Reports a declared or inferred type that holds `Dynamic` or `Any`. True when it did. **/
	function checkDeclaration(name:String, type:Type, pos:Position, meta:Null<MetaAccess>):Bool {
		if (untypedPart(type) == null || allows(meta)) {
			return false;
		}
		add(nameIn(placeOf(pos), name), "type", '$name has the type ${show(type)}. $ADVICE_TYPE');
		return true;
	}

	function checkAlias(alias:DefType):Void {
		if (!sources.isApp(placeOf(alias.pos)) || allows(alias.meta)) {
			return;
		}
		switch (alias.type) {
			// The hidden types of a class, an enum or an abstract, not a typedef.
			case TAnonymous(_.get().status => AClassStatics(_) | AEnumStatics(_) | AAbstractStatics(_)):
			case TAnonymous(_.get().fields => fields):
				for (field in fields) {
					checkDeclaration(field.name, field.type, field.pos, field.meta);
				}
			case type:
				checkDeclaration(alias.name, type, alias.pos, alias.meta);
		}
	}

	function checkAbstract(type:AbstractType):Void {
		if (!sources.isApp(placeOf(type.pos)) || allows(type.meta)) {
			return;
		}
		if (checkDeclaration(type.name, type.type, type.pos, null)) {
			return;
		}
		for (conversion in type.from.concat(type.to)) {
			if (conversion.field == null && checkDeclaration(type.name, conversion.t, type.pos, null)) {
				return;
			}
		}
	}

	// ----- Expressions -----

	/**
		`outer` is the place of the parent. A node at the same place as its parent
		is inside the expansion of one written expression. `used` is false for a
		value that the code throws away. `accounted` is true when the parent is
		already the finding for this value.
	**/
	function visit(expr:TypedExpr, outer:Place, used:Bool, accounted:Bool):Void {
		var place = placeOf(expr.pos);
		if (!sources.isApp(place)) {
			// Library code that Haxe inlined; the arguments can still be of the user.
			TypedExprTools.iter(expr, child -> visit(child, place, true, false));
			return;
		}
		var outermost = !samePlace(place, outer);
		if (outermost && isAllowedExpr(expr, place)) {
			allowed.push(place);
			switch (expr.expr) {
				case TVar(variable, _):
					reportedLocals.set(variable.id, true);
				case _:
			}
			return;
		}
		switch (expr.expr) {
			case TVar(variable, init):
				var before = findings.length;
				if (init != null) {
					visit(init, place, true, false);
				}
				checkLocal(variable, place, findings.length > before);
			case TFunction(f):
				for (arg in f.args) {
					checkLocal(arg.v, place, false, true);
				}
				visit(f.expr, place, !isVoid(f.t), false);
			case TTry(body, catches):
				visit(body, place, used, false);
				for (entry in catches) {
					checkCatch(entry.v, place);
					visit(entry.expr, place, used, false);
				}
			// The body of `() -> value`. A compile server keeps it as a block with
			// the type Dynamic; the value is the operand of the `return`.
			case TBlock([body = {expr: TReturn(_)}]):
				visit(body, place, used, accounted);
			case TBlock(items):
				checkResult(expr, place, outermost, used, accounted);
				for (index => item in items) {
					visit(item, place, used && index == items.length - 1, accounted);
				}
			case TIf(condition, yes, no):
				visit(condition, place, true, false);
				visit(yes, place, used, false);
				if (no != null) {
					visit(no, place, used, false);
				}
			case TWhile(condition, body, _):
				visit(condition, place, true, false);
				visit(body, place, false, false);
			case TSwitch(subject, cases, fallback):
				visit(subject, place, true, false);
				for (entry in cases) {
					for (value in entry.values) {
						visit(value, place, true, false);
					}
					visit(entry.expr, place, used, false);
				}
				if (fallback != null) {
					visit(fallback, place, used, false);
				}
			case TCast(operand, null) if (sources.startsWith(place, ~/^cast\b/)):
				if (!accounted) {
					add(place, "cast", 'This cast is not checked. $ADVICE_CAST');
				}
				visit(operand, place, true, true);
			case TParenthesis(operand) if (outermost && isUntyped(expr.t) && !isUntyped(withoutConversions(operand).t)):
				add(place, "type", 'This expression gives a typed value the type ${show(expr.t)}. $ADVICE_TYPE');
				visit(operand, place, true, true);
			case TCast(operand, null) | TMeta(_, operand) | TParenthesis(operand):
				var reported = checkResult(expr, place, outermost, used, accounted);
				visit(operand, place, used, accounted || reported);
			case TCall(callee, args):
				var written = !samePlace(place, placeOf(callee.pos));
				var reported = accounted;
				if (written && isRawJavaScript(callee)) {
					add(place, "raw", 'js.Syntax.code writes JavaScript that Haxe does not check. $ADVICE_EXTERN');
					reported = true;
				} else if (isUntyped(callee.t)) {
					// The callee is the finding.
				} else if (written && used && !accounted && holdsUntyped(expr.t) && !isReflect(callee) && !isDeclaredInApp(callee)) {
					addValue(expr, place);
					reported = true;
				} else if (!written) {
					reported = checkResult(expr, place, outermost, used, accounted) || accounted;
				}
				if (written) {
					checkCallbacks(callee.t, args);
				}
				visit(callee, place, true, reported);
				for (arg in args) {
					visit(arg, place, true, false);
				}
			case TField(base, access):
				if (isReflect(expr)) {
					addReflect(place);
					return;
				}
				var untypedBase = isUntyped(base.t);
				var reported = accounted;
				if (untypedBase) {
					// The first untyped value of a chain is the cause. A local
					// variable of the user is reported where it is declared.
					if (!accounted && isUnreportedLocal(base) && access.match(FDynamic(_)) && names(place, access)) {
						add(place, "value", 'Haxe does not know the field ${fieldName(access)}, because the value has the type ${show(base.t)}. $ADVICE_VALUE');
						reported = true;
					}
				} else if (used && !accounted && !isReportedLocal(base) && holdsUntyped(expr.t) && names(place, access) && !isDeclaredInApp(expr)) {
					addValue(expr, place);
					reported = true;
				}
				visit(base, place, true, reported && !untypedBase);
			case TArray(base, index):
				var untypedBase = isUntyped(base.t);
				var reported = accounted;
				if (!accounted
					&& sources.endsWith(place, ~/\]$/)
					&& (untypedBase ? isUnreportedLocal(base) : used && !isReportedLocal(base) && holdsUntyped(expr.t))) {
					addValue(untypedBase ? base : expr, place);
					reported = true;
				}
				visit(base, place, true, reported && !untypedBase);
				visit(index, place, true, false);
			case _:
				TypedExprTools.iter(expr, child -> visit(child, place, true, false));
		}
	}

	/**
		Reports a written call whose code Haxe inlined, such as `haxe.Json.parse`.
		Only the type of the whole call is a matter of the user.
	**/
	function checkResult(expr:TypedExpr, place:Place, outermost:Bool, used:Bool, accounted:Bool):Bool {
		if (!outermost || accounted) {
			return false;
		}
		if (sources.startsWith(place, REFLECT_TEXT)) {
			addReflect(place);
			return true;
		}
		var inner = innerResult(expr);
		if (!used
			|| !isUntyped(expr.t)
			|| !isUntyped(inner.t)
			|| inner.expr.match(TLocal(_))
			|| !sources.startsWith(place, ~/^[A-Za-z_]/)) {
			return false;
		}
		if (!sources.endsWith(place, ~/[\w)\]]$/)
			|| sources.startsWith(place, ~/^(cast|do|for|function|if|new|return|switch|throw|try|untyped|while)\b/)) {
			return false;
		}
		addValue(expr, place);
		return true;
	}

	/** The value below every unchecked conversion. **/
	static function withoutConversions(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TCast(operand, null) | TMeta(_, operand) | TParenthesis(operand): withoutConversions(operand);
			case _: expr;
		}
	}

	/** The value below the conversions that Haxe adds at the same place: a typed value that goes to `Dynamic` is no finding. **/
	static function innerResult(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TCast(operand, null) | TMeta(_, operand) | TParenthesis(operand) if (samePlace(placeOf(expr.pos), placeOf(operand.pos))):
				innerResult(operand);
			case _: expr;
		}
	}

	/**
		A library can give `Dynamic` to a function that the user passes. Haxe then
		accepts every type for the argument, and an argument without a type gets
		one from its use, so the function itself shows nothing.
	**/
	function checkCallbacks(callee:Type, args:Array<TypedExpr>):Void {
		var params = switch (Context.follow(callee)) {
			case TFun(params, _): params;
			case _: return;
		}
		for (index => arg in args) {
			switch [arg.expr, params[index] == null ? null : Context.follow(params[index].t)] {
				case [TFunction(f), TFun(given, _)]:
					var place = placeOf(arg.pos);
					for (position => own in f.args) {
						if (position < given.length && isUntyped(given[position].t) && !holdsUntyped(own.v.t) && declaresArgument(own.v, place)) {
							add(nameIn(place, own.v.name), "type",
								'The library gives ${own.v.name} a value of the type ${show(given[position].t)}, so Haxe does not check its use. $ADVICE_VALUE');
							reportedLocals.set(own.v.id, true);
						}
					}
				case _:
			}
		}
	}

	function declaresArgument(variable:TVar, place:Place):Bool {
		return sources.isApp(place) && sources.contains(place, new EReg("\\b" + EReg.escape(variable.name) + "\\b", ""));
	}

	function checkLocal(variable:TVar, place:Place, initReported:Bool, isArgument = false):Void {
		if (untypedPart(variable.t) == null) {
			return;
		}
		if (initReported) {
			reportedLocals.set(variable.id, true);
			return;
		}
		// A variable of a macro or of an inlined function has no declaration at its position.
		var name = EReg.escape(variable.name);
		var written = isArgument ? declaresArgument(variable,
			place) : sources.startsWith(place, new EReg("^((static|inline|var|final)\\b|" + name + "\\b)", ""));
		if (written) {
			add(nameIn(place, variable.name), "type", '${variable.name} has the type ${show(variable.t)}. $ADVICE_TYPE');
			reportedLocals.set(variable.id, true);
		}
	}

	function checkCatch(variable:TVar, place:Place):Void {
		var clause = new EReg("\\bcatch\\s*\\(\\s*" + EReg.escape(variable.name) + "\\b", "");
		if (untypedPart(variable.t) != null && sources.contains(place, clause)) {
			add(sources.find(place, clause), "type", '${variable.name} has the type ${show(variable.t)}. Catch haxe.Exception, or the class of the error.');
			reportedLocals.set(variable.id, true);
		}
	}

	/**
		Haxe keeps no trace of `untyped` in the typed code, but it marks the field.
		The text of the field then gives the places.
	**/
	function checkUntypedKeyword(field:Place):Void {
		for (place in sources.words(field, "untyped")) {
			if (!isAllowedAt(place) && !Lambda.exists(allowed, range -> range.min <= place.min && place.max <= range.max)) {
				add(place, "untyped", 'untyped stops the type check of this expression. $ADVICE_EXTERN');
			}
		}
	}

	// ----- Messages -----
	static inline final ALLOW = 'To allow this one place, write @:rubyAllowUntyped("reason") before it.';
	static inline final ADVICE_TYPE = 'Use a precise type: a typedef, an enum, a type parameter, or a typed extern. $ALLOW';
	static inline final ADVICE_VALUE = 'Declare what the library returns with a typed extern, or check the value in one function that returns a precise type. $ALLOW';
	static inline final ADVICE_CAST = 'Use cast(value, Type) or Std.downcast(value, Type), which check the class, or give the value its type where it comes from. $ALLOW';
	static inline final ADVICE_EXTERN = 'Declare a small typed extern for the API. $ALLOW';
	static inline final ADVICE_REFLECT = 'Use a typedef with the fields, haxe.DynamicAccess<T> for a record of one value type, or a Map. $ALLOW';

	function addValue(expr:TypedExpr, place:Place):Void {
		add(place, "value", 'This value has the type ${show(expr.t)}, so Haxe does not check its use. $ADVICE_VALUE');
	}

	function addReflect(place:Place):Void {
		add(place, "reflect", 'Reflect uses a field by its name, and Haxe does not check the name or the type. $ADVICE_REFLECT');
	}

	function add(place:Place, kind:String, message:String):Void {
		// A generic class, or a function that Haxe inlined, has the same source more than once.
		var key = '$kind:${place.file}:${place.min}';
		if (!keys.exists(key)) {
			keys.set(key, true);
			findings.push({place: place, kind: kind, message: message});
		}
	}

	// ----- The marker -----

	/** True when the metadata has the marker with a reason. A marker without a reason allows nothing. **/
	function allows(meta:Null<MetaAccess>):Bool {
		if (meta == null || !meta.has(ALLOW_META)) {
			return false;
		}
		for (entry in meta.extract(ALLOW_META)) {
			switch (entry.params) {
				case [{expr: EConst(CString(StringTools.trim(_) => reason))}] if (reason != ""):
					return true;
				case _:
					addMissingReason(placeOf(entry.pos));
			}
		}
		return false;
	}

	/** Haxe drops the metadata of an expression after typing, so the marker is read from the source. **/
	function isAllowedExpr(expr:TypedExpr, place:Place):Bool {
		return switch (expr.expr) {
			// `@:marker a == b` starts at the same place as `a`; only `a` is meant.
			case TBinop(_, _, _): false;
			case _: isAllowedAt(place);
		}
	}

	function isAllowedAt(place:Place):Bool {
		if (!sources.hasMarker(place.file)) {
			return false;
		}
		var before = sources.before(place, ALLOW_LOOKBEHIND);
		if (!ALLOW_BEFORE.match(before)) {
			return false;
		}
		var reason = ALLOW_BEFORE.matched(1);
		if (reason == null || ~/^.\s*.$/.match(reason)) {
			addMissingReason({file: place.file, min: place.min, max: place.max});
			return false;
		}
		return true;
	}

	function addMissingReason(place:Place):Void {
		add(place, "reason", '@:rubyAllowUntyped needs a reason: @:rubyAllowUntyped("why this place cannot have a type").');
	}

	// ----- Types -----

	/** The first `Dynamic` or `Any` in a type as it is written, or null. A named type of a library is not opened. **/
	static function untypedPart(type:Type):Null<Type> {
		return switch (type) {
			case TDynamic(_): type;
			case TMono(_.get() => bound): bound == null ? null : untypedPart(bound);
			case TLazy(resolve): untypedPart(resolve());
			case TAbstract(_.get() => {pack: [], name: "Any"}, _): type;
			case TAbstract(_, params) | TInst(_, params) | TEnum(_, params): firstUntyped(params);
			case TType(_.get().type => aliased, params): firstUntyped(params) ?? (aliased.match(TDynamic(_)) ? type : null);
			case TFun(args, result): firstUntyped([for (arg in args) arg.t]) ?? untypedPart(result);
			case TAnonymous(_.get().fields => fields): firstUntyped([for (field in fields) field.type]);
		}
	}

	static function firstUntyped(types:Array<Type>):Null<Type> {
		for (type in types) {
			var part = untypedPart(type);
			if (part != null) {
				return part;
			}
		}
		return null;
	}

	/** True when the value itself is `Dynamic` or `Any`, also as `Null<Dynamic>`. **/
	static function isUntyped(type:Type):Bool {
		return switch (type) {
			case TDynamic(_): true;
			case TMono(_.get() => bound): bound != null && isUntyped(bound);
			case TLazy(resolve): isUntyped(resolve());
			case TAbstract(_.get() => {pack: [], name: "Any"}, _): true;
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): isUntyped(inner);
			case TType(_.get().type => aliased, _): isUntyped(aliased);
			case _: false;
		}
	}

	/** True when a value is untyped, or gives untyped values, as `Array<Dynamic>` and `Promise<Dynamic>` do. **/
	static function holdsUntyped(type:Type):Bool {
		return isUntyped(type) || switch (type) {
			case TMono(_.get() => bound): bound != null && holdsUntyped(bound);
			case TLazy(resolve): holdsUntyped(resolve());
			case TAbstract(_, params) | TInst(_, params) | TEnum(_, params) | TType(_, params): firstUntyped(params) != null;
			case _: false;
		}}

	static function isVoid(type:Type):Bool {
		return switch (Context.follow(type)) {
			case TAbstract(_.get() => {pack: [], name: "Void"}, _): true;
			case _: false;
		}
	}

	static function show(type:Type):String {
		return TypeTools.toString(type);
	}

	/** True when the name is a member of a parent that is not application code, which then chooses its type. **/
	function inheritsFromLibrary(owner:ClassType, name:String):Bool {
		var parents = [for (parent in owner.interfaces) parent.t.get()];
		if (owner.superClass != null) {
			parents.push(owner.superClass.t.get());
		}
		for (parent in parents) {
			var here = !sources.isApp(placeOf(parent.pos)) && Lambda.exists(parent.fields.get(), field -> field.name == name);
			if (here || inheritsFromLibrary(parent, name)) {
				return true;
			}
		}
		return false;
	}

	/** True for a member of the application. Its declaration is the place that is reported or allowed. **/
	function isDeclaredInApp(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TField(_, FInstance(_.get() => owner, _, _.get().name => name)) if (inheritsFromLibrary(owner, name)): false;
			case TField(_, FInstance(_, _, _.get() => field) | FStatic(_, _.get() => field) | FAnon(_.get() => field) | FClosure(_, _.get() => field)):
				var place = placeOf(field.pos);
				sources.isApp(place) && declares(place, field.name);
			case _: false;
		}
	}

	function isReportedLocal(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TLocal(variable): reportedLocals.exists(variable.id);
			case TParenthesis(inner) | TMeta(_, inner): isReportedLocal(inner);
			case _: false;
		}
	}

	function isUnreportedLocal(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TLocal(variable): !reportedLocals.exists(variable.id);
			case TParenthesis(inner) | TMeta(_, inner): isUnreportedLocal(inner);
			case _: false;
		}
	}

	function isReflect(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TField(_, access = FStatic(_.get() => {
				pack: [],
				name: "Reflect"
			}, _.get().name => name)): REFLECT_ACCESS.contains(name) && names(placeOf(expr.pos), access);
			case _: false;
		}
	}

	static function isRawJavaScript(callee:TypedExpr):Bool {
		return switch (callee.expr) {
			case TField(_, FStatic(_.get() => {pack: ["js"], name: "Syntax"}, _.get().name => "code" | "plainCode")): true;
			case _: false;
		}
	}

	/** True when the text at `place` ends with the name of the field, so the user wrote the access. **/
	function names(place:Place, access:FieldAccess):Bool {
		return sources.endsWith(place, new EReg("\\b" + EReg.escape(fieldName(access)) + "$", ""));
	}

	static function fieldName(access:FieldAccess):String {
		return switch (access) {
			case FInstance(_, _, _.get().name => name) | FStatic(_, _.get().name => name) | FAnon(_.get().name => name) | FClosure(_, _.get().name => name):
				name;
			case FEnum(_, field): field.name;
			case FDynamic(name): name;
		}
	}

	// ----- Places -----

	/** True when the text at the position of a field declares this field. A field of a build macro often has the position of the class. **/
	function declares(place:Place, name:String):Bool {
		return sources.contains(place, new EReg("(\\b(var|final|function)\\s+\\??|^\\??)" + EReg.escape(name) + "\\b", ""));
	}

	/** The name inside a declaration, so that the message does not mark the whole body. **/
	function nameIn(place:Place, name:String):Place {
		return sources.find(place, new EReg("\\b" + EReg.escape(name) + "\\b", "")) ?? place;
	}

	static function placeOf(pos:Position):Place {
		return Context.getPosInfos(pos);
	}

	static function samePlace(left:Place, right:Place):Bool {
		return left.min == right.min && left.max == right.max && left.file == right.file;
	}
}

/**
	The source text of the compiled files, and which of them belong to the
	application. A Haxe position counts characters, as a macro string does.
**/
private class SourceFiles {
	/** Files that only a RailsHx class path has: they mark it, wherever the application keeps it. **/
	static final FRAMEWORK_FILES = [
		"reflaxe/macros/StrictTypes.hx",
		"reflaxe/ruby/CompilerInit.hx",
		"reflaxe/ReflectCompiler.hx"
	];

	/** Directories that hold code of others by convention. **/
	static final FOREIGN_DIRECTORIES = [".haxelib", "node_modules", "vendor"];

	final root = Path.addTrailingSlash(normalize(Sys.getCwd()));
	final frameworkRoots:Array<String>;
	final appFiles = new Map<String, Bool>();
	final appDirectories = new Map<String, Bool>();
	final contents = new Map<String, Null<String>>();
	final markers = new Map<String, Bool>();

	public function new() {
		frameworkRoots = [
			for (classPath in Context.getClassPath())
				if (Lambda.exists(FRAMEWORK_FILES, file -> FileSystem.exists(Path.join([classPath, file])))) Path.addTrailingSlash(absolute(classPath))
		];
	}

	/** True for a file below the working directory that is not part of a library. **/
	public function isApp(place:Place):Bool {
		var known = appFiles.get(place.file);
		if (known == null) {
			var path = absolute(place.file);
			known = StringTools.startsWith(path, root)
				&& isAppDirectory(Path.directory(path))
				&& !Lambda.exists(frameworkRoots, directory -> StringTools.startsWith(path, directory))
				&& contentOf(place.file) != null;
			appFiles.set(place.file, known);
		}
		return known;
	}

	/** A library has a `haxelib.json`, or lies in a directory for code of others. **/
	function isAppDirectory(directory:String):Bool {
		if (directory.length + 1 <= root.length) {
			return true;
		}
		var known = appDirectories.get(directory);
		if (known == null) {
			known = !FOREIGN_DIRECTORIES.contains(Path.withoutDirectory(directory))
				&& !FileSystem.exists(directory + "/haxelib.json")
				&& isAppDirectory(Path.directory(directory));
			appDirectories.set(directory, known);
		}
		return known;
	}

	public function startsWith(place:Place, pattern:EReg):Bool {
		return pattern.match(text(place.file, place.min, Std.int(Math.min(place.max, place.min + 80))));
	}

	public function endsWith(place:Place, pattern:EReg):Bool {
		return pattern.match(text(place.file, Std.int(Math.max(place.min, place.max - 80)), place.max));
	}

	public function contains(place:Place, pattern:EReg):Bool {
		return pattern.match(text(place.file, place.min, place.max));
	}

	public function before(place:Place, length:Int):String {
		return text(place.file, Std.int(Math.max(0, place.min - length)), place.min);
	}

	/** The place of the first match, or null. **/
	public function find(place:Place, pattern:EReg):Null<Place> {
		if (!contains(place, pattern)) {
			return null;
		}
		var min = place.min + pattern.matchedLeft().length;
		return {file: place.file, min: min, max: min + pattern.matched(0).length};
	}

	/** The places of a keyword, without those in comments, strings and regular expressions. **/
	public function words(place:Place, word:String):Array<Place> {
		var token = new EReg("//[^\\n]*|/\\*[\\s\\S]*?\\*/|\"(?:[^\"\\\\]|\\\\[\\s\\S])*\"|'(?:[^'\\\\]|\\\\[\\s\\S])*'|~/(?:[^/\\\\\\n]|\\\\.)*/|\\b"
			+ word
			+ "\\b", "");
		var found:Array<Place> = [];
		var rest = place;
		while (rest.min < rest.max) {
			var match = find(rest, token);
			if (match == null) {
				break;
			}
			if (match.max - match.min == word.length && token.matched(0) == word) {
				found.push(match);
			}
			rest = {file: place.file, min: match.max, max: place.max};
		}
		return found;
	}

	public function hasMarker(file:String):Bool {
		var known = markers.get(file);
		if (known == null) {
			var content = contentOf(file);
			known = content != null && content.indexOf("@" + StrictTypes.ALLOW_META) >= 0;
			markers.set(file, known);
		}
		return known;
	}

	function text(file:String, min:Int, max:Int):String {
		var content = contentOf(file);
		return content == null ? "" : content.substring(min, max);
	}

	function contentOf(file:String):Null<String> {
		if (!contents.exists(file)) {
			contents.set(file, FileSystem.exists(file) && !FileSystem.isDirectory(file) ? File.getContent(file) : null);
		}
		return contents.get(file);
	}

	static function absolute(path:String):String {
		return normalize(Path.isAbsolute(path) ? path : Path.join([Sys.getCwd(), path]));
	}

	static function normalize(path:String):String {
		return Path.normalize(path).split("\\").join("/");
	}
}
#end
