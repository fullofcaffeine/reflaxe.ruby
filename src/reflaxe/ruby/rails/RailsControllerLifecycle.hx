package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import reflaxe.data.ClassFuncData;
import reflaxe.data.ClassVarData;
import reflaxe.ruby.ast.RubySymbolLiteral.rubySymbolLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fullTypeName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.hasMeta;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.compiler.RubyMethodFields;
import reflaxe.ruby.naming.RubyNaming;

/**
	The one metadata rule of `RubyCompiler` that the legacy filter metadata needs.

	Model validations and other class macros use the same rule, so the root keeps
	it and passes it in. This module then needs no dependency back on
	`RubyCompiler`.
**/
typedef RailsControllerLifecycleFacts = {
	/** The Ruby code of a literal metadata argument, such as an `if:` option. **/
	final metadataValueCode:haxe.macro.Expr->String;
}

/**
	One declaration of a controller `lifecycle` block, read from its marker call.

	`kind` is the Rails class macro: a filter such as `before_action`,
	`protect_from_forgery`, or `rescue_from`. The fields a kind does not use are
	empty. `method`, `only`, and `except` keep the Haxe names; the line emitter
	converts them to Ruby names. `pos` is the source position of the declaration,
	for diagnostics.
**/
typedef RailsControllerLifecycleEntry = {
	final kind:String;
	final method:String;
	final only:Array<String>;
	final except:Array<String>;
	final exceptions:Array<String>;
	final strategy:String;
	final prepend:Bool;
	final pos:Position;
}

/**
	The typed record of the `static final lifecycle = { ... }` field of one
	`@:railsController` class.

	`RailsControllerLifecycle.declaration` makes one record for each controller.
	The line emitter and the required-filter coverage check both read it, so
	neither parses marker calls itself.

	The record reads each entry the first time a caller asks for it, and keeps
	the result. This order is part of the diagnostic contract: a compile error
	stops the compilation, and the first error must stay the same as before the
	record existed. The coverage check runs only in strict mode, before the
	field-shape checks of the line emitter. Without strict mode, the field-shape
	checks run first, and each entry is read immediately before its own
	line check.
**/
class RailsControllerLifecycleDecl {
	/** The `lifecycle` field, or null when the controller does not declare it. **/
	public final field:Null<ClassVarData>;

	var sources:Null<Array<TypedExpr>> = null;
	final entries:Array<RailsControllerLifecycleEntry> = [];

	public function new(field:Null<ClassVarData>) {
		this.field = field;
	}

	/**
		Calls `visit` for each declaration, in source order.

		A missing field or a field without an initializer has no declarations
		here. `RailsControllerLifecycle.lines` reports those cases.
	**/
	public function each(visit:RailsControllerLifecycleEntry->Void):Void {
		var pending = sources;
		if (pending == null) {
			var expr = field == null ? null : field.field.expr();
			pending = expr == null ? [] : railsControllerLifecycleEntries(expr);
			sources = pending;
		}
		for (index in 0...pending.length) {
			if (index == entries.length) {
				entries.push(railsControllerLifecycleDecl(pending[index]));
			}
			visit(entries[index]);
		}
	}

	/**
		The `beforeAction` guards that cover each instance method, by action name
		and then by guard method name.

		A `skipBeforeAction` declaration removes a guard that an earlier
		declaration added. The strict required-filter check of the root reads this
		map to prove that an action which calls a guarded value has its guard.
	**/
	public function protectedFiltersByAction(funcFields:Array<ClassFuncData>):Map<String, Map<String, Bool>> {
		var out:Map<String, Map<String, Bool>> = new Map();
		var actions = [
			for (field in funcFields)
				if (!field.isStatic && field.expr != null && !hasMeta(field.field.meta, ":rubyExternStub")) field.field.name
		];
		each(function(decl:RailsControllerLifecycleEntry) {
			switch (decl.kind) {
				case "before_action":
					for (action in actions) {
						if (!railsLifecycleCoversAction(decl.only, decl.except, action)) {
							continue;
						}
						var filters = out.get(action);
						if (filters == null) {
							filters = new Map();
							out.set(action, filters);
						}
						filters.set(decl.method, true);
					}
				case "skip_before_action":
					for (action in actions) {
						if (!railsLifecycleCoversAction(decl.only, decl.except, action)) {
							continue;
						}
						var filters = out.get(action);
						if (filters != null) {
							filters.remove(decl.method);
						}
					}
				case _:
			}
		});
		return out;
	}

	static function railsLifecycleCoversAction(only:Array<String>, except:Array<String>, action:String):Bool {
		if (only.length > 0 && only.indexOf(action) == -1) {
			return false;
		}
		if (except.indexOf(action) != -1) {
			return false;
		}
		return true;
	}

	static function railsControllerLifecycleEntries(expr:TypedExpr):Array<TypedExpr> {
		var unwrapped = unwrapTypedExpr(expr);
		return switch (unwrapped.expr) {
			case TBlock(entries):
				entries;
			case TArrayDecl(values) if (values.length == 0):
				[];
			case TCall(_, _):
				[unwrapped];
			case _:
				Context.error("Rails controller lifecycle must be a Haxe block: `static final lifecycle = { beforeAction(...); rescueFrom(...); }`.",
					unwrapped.pos);
				[];
		}
	}

	/**
		Reads one `rails.action_controller.LifecycleDecl` marker call.

		The `rails.macros.ControllerDsl` macros write these calls with literal
		arguments only. Each other expression in the block is a compile error.
	**/
	static function railsControllerLifecycleDecl(expr:TypedExpr):RailsControllerLifecycleEntry {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params) if (isRailsControllerLifecycleMarker(callee, "filter") && params.length == 4):
				var kind = railsControllerLifecycleStringValue(params[0], "filter kind");
				var method = railsControllerLifecycleStringValue(params[1], "filter method");
				{
					kind: kind,
					method: method,
					only: railsControllerLifecycleStringArray(params[2], "only"),
					except: railsControllerLifecycleStringArray(params[3], "except"),
					exceptions: [],
					strategy: "",
					prepend: false,
					pos: expr.pos
				};
			case TCall(callee, params) if (isRailsControllerLifecycleMarker(callee, "rescue") && params.length == 2):
				{
					kind: "rescue_from",
					method: railsControllerLifecycleStringValue(params[0], "rescue method"),
					only: [],
					except: [],
					exceptions: railsControllerLifecycleStringArray(params[1], "exceptions"),
					strategy: "",
					prepend: false,
					pos: expr.pos
				};
			case TCall(callee, params) if (isRailsControllerLifecycleMarker(callee, "protectFromForgery") && params.length == 4):
				{
					kind: "protect_from_forgery",
					method: "",
					only: railsControllerLifecycleStringArray(params[2], "only"),
					except: railsControllerLifecycleStringArray(params[3], "except"),
					exceptions: [],
					strategy: railsControllerLifecycleStringValue(params[0], "forgery protection strategy"),
					prepend: railsControllerLifecycleBoolValue(params[1], "forgery protection prepend"),
					pos: expr.pos
				};
			case _:
				Context.error("Rails controller lifecycle entries must be produced by rails.macros.ControllerDsl declarations.", expr.pos);
				{
					kind: "",
					method: "",
					only: [],
					except: [],
					exceptions: [],
					strategy: "",
					prepend: false,
					pos: expr.pos
				};
		}
	}

	static function isRailsControllerLifecycleMarker(expr:TypedExpr, name:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FStatic(classRef, fieldRef)): fullTypeName(classRef.get().pack,
					classRef.get().name) == "rails.action_controller.LifecycleDecl" && fieldRef.get().name == name;
			case _:
				false;
		}
	}

	static function railsControllerLifecycleStringValue(expr:TypedExpr, name:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _:
				Context.error("Rails controller lifecycle \"" + name + "\" must be a string marker value.", expr.pos);
				"";
		}
	}

	static function railsControllerLifecycleBoolValue(expr:TypedExpr, name:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TBool(value)): value;
			case _:
				Context.error("Rails controller lifecycle \"" + name + "\" must be a boolean marker value.", expr.pos);
				false;
		}
	}

	static function railsControllerLifecycleStringArray(expr:TypedExpr, name:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				[for (value in values) railsControllerLifecycleStringArrayValue(value, name)];
			case _:
				Context.error("Rails controller lifecycle \"" + name + "\" must be an array marker value.", expr.pos);
				[];
		}
	}

	static function railsControllerLifecycleStringArrayValue(expr:TypedExpr, name:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _:
				Context.error("Rails controller lifecycle field \"" + name + "\" must contain only string carrier values.", expr.pos);
				"";
		}
	}
}

/**
	Lowers the filter, forgery-protection, and rescue class macros of a
	`@:railsController` class to Ruby lines.

	The canonical source is `static final lifecycle = { beforeAction(...);
	protectFromForgery(...); rescueFrom(...); }`. The `rails.macros.ControllerDsl`
	macros rewrite that block into `rails.action_controller.LifecycleDecl` marker
	calls whose arguments are literals. `declaration` reads the markers into one
	`RailsControllerLifecycleDecl` record, and `lines` emits `before_action`,
	`protect_from_forgery`, `rescue_from`, and the other class-macro lines from
	it. The legacy `@:beforeAction`, `@:afterAction`, `@:aroundAction`, and
	`@:railsFilter` method metadata lowers to the same kind of line for
	compatibility.

	Every input is a literal, so the module lowers no expression and keeps no
	state. The root emits the controller class and its methods, and owns the
	strict required-filter check, which reads the record.
**/
class RailsControllerLifecycle {
	final facts:RailsControllerLifecycleFacts;

	public function new(facts:RailsControllerLifecycleFacts) {
		this.facts = facts;
	}

	/**
		The lifecycle record of one controller. Make it one time for each class.

		This call reports nothing. The record reads its entries when a caller
		first asks for them.
	**/
	public static function declaration(varFields:Array<ClassVarData>):RailsControllerLifecycleDecl {
		var found:Null<ClassVarData> = null;
		for (field in varFields) {
			if (field.field.name == "lifecycle") {
				found = field;
			}
		}
		return new RailsControllerLifecycleDecl(found);
	}

	/** True for the `lifecycle` field, which the root must not emit as a Ruby field. **/
	public static function isLifecycleField(field:ClassVarData):Bool {
		return field.field.name == "lifecycle";
	}

	/**
		The class-macro lines of `static final lifecycle = { ... }`.

		A controller without the field, or with a field that is not static or has
		no initializer, is a compile error and returns no lines.
	**/
	public function lines(classType:ClassType, lifecycle:RailsControllerLifecycleDecl):Array<String> {
		var field = lifecycle.field;
		if (field == null) {
			Context.error("@:railsController class "
				+ classType.name
				+ " must declare `static final lifecycle = { ... }`. Use `[]` when the controller has no filters or rescues.",
				classType.pos);
			return [];
		}
		if (!field.isStatic) {
			Context.error("Rails controller lifecycle must be static: `static final lifecycle = { ... }`.", field.field.pos);
			return [];
		}
		if (field.field.expr() == null) {
			Context.error("Rails controller lifecycle must have a block initializer: `static final lifecycle = { ... }`.", field.field.pos);
			return [];
		}
		var lines:Array<String> = [];
		lifecycle.each(function(decl:RailsControllerLifecycleEntry) {
			switch (decl.kind) {
				case "before_action" | "after_action" | "around_action" | "skip_before_action" | "skip_after_action" | "skip_around_action":
					lines.push(decl.kind + " " + railsControllerLifecycleMethodSymbol(decl.method) + railsControllerLifecycleOptions(decl));
				case "protect_from_forgery":
					lines.push("protect_from_forgery " + railsControllerForgeryProtectionOptions(decl));
				case "rescue_from":
					if (decl.exceptions.length == 0) {
						Context.error("rescueFrom lifecycle declaration must include at least one exception.", decl.pos);
					} else {
						lines.push("rescue_from " + decl.exceptions.join(", ") + ", with: " + rubySymbolLiteral(RubyNaming.toMethodName(decl.method)));
					}
				case other:
					Context.error("Unsupported Rails controller lifecycle declaration \""
						+ other
						+
						"\". Use beforeAction, afterAction, aroundAction, skipBeforeAction, skipAfterAction, skipAroundAction, protectFromForgery, or rescueFrom.",
						decl.pos);
			}
		});
		return lines;
	}

	/**
		The class-macro lines of the legacy `@:beforeAction`, `@:afterAction`,
		`@:aroundAction`, and `@:railsFilter` metadata on controller methods. The
		root appends them after `lines`.
	**/
	public function metadataLines(funcFields:Array<ClassFuncData>):Array<String> {
		var lines:Array<String> = [];
		for (field in funcFields) {
			for (filter in railsControllerFilters(field)) {
				lines.push(filter.kind + " " + rubySymbolLiteral(filter.method) + filter.options);
			}
		}
		return lines;
	}

	/**
		A filter method name that already ends in `!` or `?` is a Ruby name, so it
		passes through. Each other name is a Haxe name and becomes snake_case.
	**/
	static function railsControllerLifecycleMethodSymbol(method:String):String {
		return isRubyBangOrPredicateMethodName(method) ? rubySymbolLiteral(method) : rubySymbolLiteral(RubyNaming.toMethodName(method));
	}

	static function isRubyBangOrPredicateMethodName(value:String):Bool {
		return value != null && ~/^[a-z_][a-z0-9_]*[!?]$/.match(value);
	}

	static function railsControllerLifecycleOptions(decl:RailsControllerLifecycleEntry):String {
		var options:Array<String> = [];
		if (decl.only.length > 0) {
			options.push("only: [" + [for (action in decl.only) rubySymbolLiteral(RubyNaming.toMethodName(action))].join(", ") + "]");
		}
		if (decl.except.length > 0) {
			options.push("except: [" + [for (action in decl.except) rubySymbolLiteral(RubyNaming.toMethodName(action))].join(", ") + "]");
		}
		return options.length == 0 ? "" : ", " + options.join(", ");
	}

	static function railsControllerForgeryProtectionOptions(decl:RailsControllerLifecycleEntry):String {
		var options:Array<String> = ["with: " + rubySymbolLiteral(decl.strategy)];
		if (decl.prepend) {
			options.push("prepend: true");
		}
		if (decl.only.length > 0) {
			options.push("only: [" + [for (action in decl.only) rubySymbolLiteral(RubyNaming.toMethodName(action))].join(", ") + "]");
		}
		if (decl.except.length > 0) {
			options.push("except: [" + [for (action in decl.except) rubySymbolLiteral(RubyNaming.toMethodName(action))].join(", ") + "]");
		}
		return options.join(", ");
	}

	function railsControllerFilters(field:ClassFuncData):Array<{kind:String, method:String, options:String}> {
		var filters:Array<{kind:String, method:String, options:String}> = [];
		var meta = field.field.meta;
		if (meta == null || meta.extract == null) {
			return filters;
		}
		var pairs:Array<{metaName:String, rubyName:String}> = [
			{metaName: ":beforeAction", rubyName: "before_action"},
			{metaName: ":afterAction", rubyName: "after_action"},
			{metaName: ":aroundAction", rubyName: "around_action"}
		];
		for (pair in pairs) {
			for (entry in meta.extract(pair.metaName)) {
				railsControllerValidateFilter(field, pair.metaName);
				filters.push({
					kind: pair.rubyName,
					method: RubyNaming.toMethodName(field.field.name),
					options: railsControllerFilterOptions(entry.params)
				});
			}
		}
		for (entry in meta.extract(":railsFilter")) {
			railsControllerValidateFilter(field, ":railsFilter");
			if (entry.params == null || entry.params.length == 0) {
				Context.error("@:railsFilter expects a Rails filter name such as \"before_action\".", field.field.pos);
				continue;
			}
			var kind = switch (entry.params[0].expr) {
				case EConst(CString(value, _)) if (isSupportedRailsControllerFilter(value)):
					RubyNaming.toMethodName(value);
				case EConst(CString(value, _)):
					Context.error("@:railsFilter unsupported filter \"" + value + "\". Use before_action, after_action, or around_action.",
						entry.params[0].pos);
					"before_action";
				case _:
					Context.error("@:railsFilter first argument must be a string literal.", entry.params[0].pos);
					"before_action";
			}
			filters.push({
				kind: kind,
				method: RubyNaming.toMethodName(field.field.name),
				options: railsControllerFilterOptions(entry.params.slice(1))
			});
		}
		return filters;
	}

	static function railsControllerValidateFilter(field:ClassFuncData, metaName:String):Void {
		if (field.isStatic) {
			Context.error(metaName + " must annotate an instance method.", field.field.pos);
		}
		if (RubyMethodFields.isHaxeConstructor(field)) {
			Context.error(metaName + " cannot annotate a constructor.", field.field.pos);
		}
		if (field.args.length > 0) {
			Context.error(metaName + " callback method must not declare Haxe arguments; Rails calls controller filters without Haxe parameters.",
				field.field.pos);
		}
	}

	static function isSupportedRailsControllerFilter(value:String):Bool {
		var normalized = RubyNaming.toMethodName(value);
		return normalized == "before_action" || normalized == "after_action" || normalized == "around_action";
	}

	function railsControllerFilterOptions(params:Null<Array<haxe.macro.Expr>>):String {
		if (params == null || params.length == 0) {
			return "";
		}
		var options = switch (params[0].expr) {
			case EObjectDecl(fields):
				[for (field in fields) railsControllerFilterOption(field.field, field.expr)];
			case _:
				Context.error("@:beforeAction/@:afterAction/@:aroundAction filter options must be an object literal.", params[0].pos);
				[];
		}
		return options.length == 0 ? "" : ", " + options.join(", ");
	}

	function railsControllerFilterOption(name:String, expr:haxe.macro.Expr):String {
		var rubyName = RubyNaming.toMethodName(name);
		var value = switch (name) {
			case "only" | "except":
				railsControllerActionListOption(expr);
			case _:
				facts.metadataValueCode(expr);
		}
		return rubyName + ": " + value;
	}

	function railsControllerActionListOption(expr:haxe.macro.Expr):String {
		return switch (expr.expr) {
			case EArrayDecl(values):
				"[" + [for (value in values) railsControllerActionSymbolOption(value)].join(", ") + "]";
			case EConst(CString(value, _)):
				rubySymbolLiteral(RubyNaming.toMethodName(value));
			case _:
				facts.metadataValueCode(expr);
		}
	}

	function railsControllerActionSymbolOption(expr:haxe.macro.Expr):String {
		return switch (expr.expr) {
			case EConst(CString(value, _)):
				rubySymbolLiteral(RubyNaming.toMethodName(value));
			case _:
				facts.metadataValueCode(expr);
		}
	}
}
#end
