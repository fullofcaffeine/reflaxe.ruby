package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.ruby.ast.RubyAST.RubyBlock;
import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyMethodParameter;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyPrecedence;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fieldAccessRawName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fullTypeName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.isAbstract;
import reflaxe.ruby.compiler.RubyMetadataLiterals.staticCallInfo;
import reflaxe.ruby.compiler.RubyStageTimes;

/** The owner path and the field name of a static-function callee, as `staticCallInfo` reads them. **/
typedef RubyStaticCallInfo = {owner:String, name:String};

/** A matcher that reads the callee and the arguments. It returns null to decline the call. **/
typedef RubyCallMatcher = (callee:TypedExpr, params:Array<TypedExpr>) -> Null<RubyExpr>;

/** A matcher of a static-function call. It returns null to decline the call. **/
typedef RubyStaticCallMatcher = (info:RubyStaticCallInfo, params:Array<TypedExpr>) -> Null<RubyExpr>;

/**
	The `RubyCompiler` entry points that the matchers of this module call. They
	are passed in, so the dependency stays one-way. Each field has the name of
	the `RubyCompiler` function it stands for.
**/
typedef RubySpecialCallHost = {
	/** Lowers an expression in value position. **/
	var compileExpr:TypedExpr->RubyExpr;

	/** Lowers argument `index`, or gives `nil` when the call has fewer arguments. **/
	var compileParam:(params:Array<TypedExpr>, index:Int) -> RubyExpr;

	/** The printed Ruby of argument `index`, for a raw Ruby template. **/
	var printParam:(params:Array<TypedExpr>, index:Int) -> String;

	/** The printed Ruby of an expression. **/
	var printInlineExpr:TypedExpr->String;

	/** Haxe `Std.string` of a value; a `null` literal is the text `null`. **/
	var compileRubyStringifyParam:TypedExpr->RubyExpr;

	/** The type argument of `Std.isOfType`: a type expression lowers to its Ruby constant. **/
	var compileTypeCheckParam:(params:Array<TypedExpr>, index:Int) -> RubyExpr;

	/** `Symbol.of(value)`: a literal is a Ruby symbol literal. **/
	var compileRubySymbol:Array<TypedExpr>->RubyExpr;

	/** A call of an `HXRuby` runtime helper. It marks the core runtime as used. **/
	var hxrubyCall:(helper:RubyRuntimeHelper, args:Array<RubyExpr>) -> RubyExpr;

	/** Marks the core runtime as used by a helper call that another service builds. **/
	var markCoreRuntimeUse:() -> Void;

	/** Allocates a synthetic local name in the method being lowered. **/
	var allocateSyntheticLocalName:String->String;

	/** Names the parameters of a compiler-made block or lambda while `build` lowers its body (`RubyLocalNames.syntheticBlockParameters`). **/
	var syntheticBlockParameters:(bases:Array<String>, build:Array<String>->RubyExpr) -> RubyExpr;

	/** The Ruby block of an inline function argument. **/
	var compileRubyBlockNode:TypedExpr->RubyBlock;

	/** A receiver whose static type is `String`. **/
	var isStringExpr:TypedExpr->Bool;

	/** A receiver that takes the Haxe `Array` lowerings. **/
	var isArrayReceiverFieldAccess:(target:TypedExpr, access:FieldAccess) -> Bool;

	/** The Ruby name of a field. Reading it validates a `@:native` field name. **/
	var fieldAccessName:FieldAccess->String;

	/** True under the `portable` profile. **/
	var isPortable:() -> Bool;

	/** True while a part of a view is lowered. **/
	var inView:() -> Bool;

	/** The `Kernel` names that the class being compiled shadows. **/
	var shadowedKernelNames:() -> Array<String>;
}

/**
	The matchers that stay in `RubyCompiler`: the explicit raw-Ruby seams, the
	callable ABI, and the RailsHx call lowerings. Each one shares helpers with
	other root lowerings, so it moves with its own slice
	(`docs/ruby-compiler-rails-module-extraction.md`). The table below decides
	which of them a call reaches.
**/
typedef RubySpecialCallMatchers = {
	var rubyInjection:RubyCallMatcher;
	var rubyExtensionExpr:RubyCallMatcher;
	var rubyPatch:RubyCallMatcher;
	var activeRecordRelation:RubyCallMatcher;
	var activeRecordProjection:RubyCallMatcher;
	var activeRecordGroup:RubyCallMatcher;
	var activeRecordSql:RubyCallMatcher;
	var actionControllerStore:RubyCallMatcher;
	var actionControllerParams:RubyCallMatcher;
	var actionControllerParamsRuntime:RubyCallMatcher;
	var actionControllerResponse:RubyCallMatcher;
	var activeStorage:RubyCallMatcher;
	var actionCable:RubyCallMatcher;
	var actionMailer:RubyCallMatcher;
	var railsTestAssertion:RubyStaticCallMatcher;
	var railsTestRequest:RubyStaticCallMatcher;
	var railsTestDeclarationOutsideTests:(name:String, pos:Position) -> RubyExpr;
	var actionCableStatic:RubyStaticCallMatcher;
	var turboStreams:RubyStaticCallMatcher;
	var activeSupportNotifications:RubyStaticCallMatcher;
	var activeStorageStatic:RubyStaticCallMatcher;
	var activeJobStatic:RubyStaticCallMatcher;
	var actionMailerStatic:RubyStaticCallMatcher;
	var railsPermitSpecField:Array<TypedExpr>->RubyExpr;
	var railsPermitSpecNested:Array<TypedExpr>->RubyExpr;
	var railsPermitSpecObject:Array<TypedExpr>->RubyExpr;
}

/**
	Which calls a matcher can claim. The dispatcher offers a call to a matcher
	only when one of the matcher's keys matches the call.
**/
enum RubySpecialCallKey {
	/**
		The callee is the identifier `name`: a `TIdent`, a local, or a field whose
		Ruby name is `name`. This key is exact, so its matchers do not check the
		callee again.
	**/
	Identifier(name:String);

	/** A field call with this Haxe name on any receiver: static, instance, anonymous, or untyped (`FDynamic`). **/
	Field(name:String);

	/** A static function of the type with this full Haxe path. **/
	StaticOwner(path:String);

	/** A static function of a type with this name in any package, such as the `Symbol_Impl_` class of an abstract. **/
	StaticOwnerName(name:String);

	/** A static function with this name, on any type. **/
	StaticField(name:String);

	/** Every call. Only for a matcher that keys on metadata. **/
	Unindexed;
}

/** One call as a table entry sees it. **/
private typedef RubySpecialCallSite = {
	var callee:TypedExpr;
	var params:Array<TypedExpr>;

	/** `staticCallInfo(callee)`, set only for a static-function callee. **/
	var info:Null<RubyStaticCallInfo>;
}

/** One row of the table: the keys of a matcher and the matcher. **/
private typedef RubySpecialCallEntry = {
	var keys:Array<RubySpecialCallKey>;
	var lower:RubySpecialCallSite->Null<RubyExpr>;
}

/**
	How a core member lowering (String, Array, `String.fromCharCode`, `Reflect`)
	reads its operands: the receiver and the arguments. A call lowers its typed
	expressions through the `RubyCompiler` entry points. A method value passes
	placeholders instead (see `RubySpecialCalls.methodValue`), so the same
	lowering builds the body of its lambda. A call in an HHX template passes the
	operands that the template printer writes (see `RubySpecialCalls.memberCall`).
**/
typedef RubyMemberOperands = {
	/** The Ruby value of an operand. **/
	var compile:TypedExpr->RubyExpr;

	/** The printed Ruby of an operand, for a raw Ruby template. **/
	var print:TypedExpr->String;

	/** The Ruby block of an inline callback, or null when a callback stays a lambda that is passed with `&`. **/
	var block:Null<TypedExpr->RubyBlock>;
}

/** A lowering of one core member: its receiver (null for a static function), its arguments, and how to read them. **/
private typedef RubyMemberLowering = (receiver:Null<TypedExpr>, params:Array<TypedExpr>, operands:RubyMemberOperands) -> Null<RubyExpr>;

/**
	Owns the dispatch of special calls: the Haxe calls that lower to something
	other than a plain Ruby method call (`Std.string(x)`, `s.substr(1)`,
	`relation.where({...})`, `__ruby__("...")`).

	**Why a table.** The calls used to go through a chain of 29 matchers and a
	final `switch` on the owner, and each matcher inspected the call and could
	decline it. Every call paid for every guard (many of them `Ref.get()` and
	type printing), and four matchers (Array, both ActiveStorage attachment
	forms, and the Minitest assertions) lowered a subtree before they decided.
	`compileExpr` offered each call twice, so a chain such as `a.pop().pop()`
	on a nested `Array` lowered its innermost receiver 3^n times.

	**The key.** `lower` reads the callee once and looks up these buckets:

	- `Identifier`: the name of a `TIdent` or local callee, or the Ruby name of
	  a field callee (`__ruby__`, `__is__`).
	- `Field`: the Haxe name of a field callee, for the receiver-shaped
	  lowerings (String, Array, ActiveRecord relation, controller stores).
	- For a static-function callee only: `StaticOwner` (the owner's full path),
	  `StaticOwnerName` (the last segment of the path, for abstract `X_Impl_`
	  classes in any package), and `StaticField` (the field name on any owner).

	**Unindexed entries.** Three matchers key on metadata that no path or name
	reveals, so every call reaches them: `rubyExtensionExpr` (field
	`@:rubyExtensionExpr`), `rubyPatch` (owner class `@:rubyPatch`), and
	`actionCable` (the ActionCable field metadata family). Each one reads one metadata
	list and declines at once.

	**First match is kept.** The rows are in the order of the old chain, and a
	call tries its candidates in row order, merging the indexed and the
	unindexed rows. The keys only skip rows whose own guard cannot accept the
	call: every matcher still checks its owner, receiver type, and argument
	count itself, and the table never claims a call for it. A call that two
	rows could claim therefore still goes to the earlier row. The overlaps are:

	- `indexOf`, `lastIndexOf`, and `toString` reach `string` before `array`.
	  The `string` row claims only a String receiver, so `toString` of an
	  Array or of an untyped value still reaches `array`.
	- `get` reaches `actionControllerStore` before `actionControllerParams`.
	- A static call whose name is also a `Field` key reaches that earlier row
	  first, which declines it by its own receiver or argument check:
	  `ProjectionRuntime.pluck` and `Assert.includes` (ActiveRecord relation),
	  `StringTools.contains`, `Reflect` `copy`, `TurboStreams.remove`, and
	  `Symbol` `toString` (string, then array), `Request.get`/`delete`
	  (controller stores), the static mailer `add`, and the static
	  ActiveStorage `attach` family.
	- `head(status)` reaches `actionControllerResponse` before any static row.
	- `named` reaches `actionCableStatic`, then `turboStreams`, then (for
	  `EventName`) `activeSupportNotifications`.

	**No lowering before a decision.** A matcher lowers a subtree only after it
	has decided to claim the call, so a declined call costs only guards.

	**Adding a lowering.** Add a case to a matcher and add its key to that
	matcher's row; a case without a key is never reached.
**/
class RubySpecialCalls {
	/** The `Array` members that `compileArrayCall` lowers. **/
	public static final ARRAY_METHODS = [
		"concat",
		"join",
		"push",
		"reverse",
		"slice",
		"sort",
		"splice",
		"toString",
		"insert",
		"remove",
		"contains",
		"indexOf",
		"lastIndexOf",
		"copy",
		"map",
		"filter",
		"resize",
		"keyValueIterator"
	];

	/** The `String` members that `compileStringCall` lowers. **/
	public static final STRING_METHODS = [
		"substr",
		"charAt",
		"charCodeAt",
		"indexOf",
		"lastIndexOf",
		"split",
		"substring",
		"toUpperCase",
		"toLowerCase",
		"toString"
	];

	/** The relation and model members that the ActiveRecord relation matcher lowers. **/
	public static final ACTIVE_RECORD_RELATION_METHODS = [
		"transaction",
		"where",
		"rewhere",
		"whereNot",
		"where_not",
		"whereExpr",
		"whereNotExpr",
		"whereSql",
		"whereNotSql",
		"whereIn",
		"whereNotIn",
		"whereBetween",
		"whereNotBetween",
		"whereGt",
		"whereGte",
		"whereLt",
		"whereLte",
		"whereNotGt",
		"whereNotGte",
		"whereNotLt",
		"whereNotLte",
		"whereNull",
		"whereNotNull",
		"whereAssociationIn",
		"unscope",
		"except",
		"only",
		"create",
		"createBang",
		"build",
		"findBy",
		"find_by",
		"exists",
		"exists?",
		"order",
		"reorder",
		"orderSql",
		"reorderSql",
		"pluck",
		"minimum",
		"maximum",
		"sum",
		"average",
		"select",
		"includes",
		"preload",
		"joins",
		"leftJoins",
		"left_joins",
		"eagerLoad",
		"eager_load",
		"lock"
	];

	/** The ActiveStorage attachment members, on an attachment ref or as static calls. **/
	public static final ACTIVE_STORAGE_ATTACHMENT_METHODS = ["attached", "attach", "attachUnchecked", "purge"];

	final host:RubySpecialCallHost;
	final entries:Array<RubySpecialCallEntry>;
	final buckets:Map<String, Array<Int>> = [];
	final unindexed:Array<Int> = [];

	/** The operands of a call: its typed expressions, lowered as `RubyCompiler` lowers them. **/
	final callOperands:RubyMemberOperands;

	/** The operands of a method value: each placeholder is the Ruby local that it names. **/
	final localOperands:RubyMemberOperands;

	public function new(host:RubySpecialCallHost, matchers:RubySpecialCallMatchers) {
		this.host = host;
		// A raw template of a call prints a lowered operand and embeds the text (`reverse`, `String.fromCharCode`).
		callOperands = {compile: host.compileExpr, print: expr -> host.printInlineExpr(expr), block: host.compileRubyBlockNode};
		localOperands = {compile: expr -> RubyLocal(placeholderName(expr)), print: placeholderName, block: null};
		entries = table(matchers);
		for (index in 0...entries.length) {
			for (key in entries[index].keys) {
				var name = bucketName(key);
				if (name == null) {
					unindexed.push(index);
				} else if (buckets.exists(name)) {
					buckets.get(name).push(index);
				} else {
					buckets.set(name, [index]);
				}
			}
		}
	}

	/**
		Lowers a special call, or returns null for an ordinary call.

		The identifier key of a field callee is read first, as the old chain did:
		reading a Ruby field name validates `@:native`, and that error must stay
		the first one for such a call.
	**/
	public function lower(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		RubyStageTimes.count(RubyStageCounter.SpecialCallLookups);
		var candidates = unindexed.copy();
		var info:Null<RubyStaticCallInfo> = null;
		switch (callee.expr) {
			case TIdent(name):
				pick(candidates, Identifier(name));
			case TLocal(variable):
				pick(candidates, Identifier(variable.name));
			case TField(_, access):
				pick(candidates, Identifier(host.fieldAccessName(access)));
				pick(candidates, Field(fieldAccessRawName(access)));
				switch (access) {
					case FStatic(_, _):
						info = staticCallInfo(callee);
						pick(candidates, StaticOwner(info.owner));
						pick(candidates, StaticOwnerName(ownerName(info.owner)));
						pick(candidates, StaticField(info.name));
					case _:
				}
			case _:
		}
		candidates.sort((left, right) -> left - right);
		var site:RubySpecialCallSite = {callee: callee, params: params, info: info};
		for (index in candidates) {
			var lowered = entries[index].lower(site);
			if (lowered != null) {
				RubyStageTimes.count(RubyStageCounter.SpecialCallClaims);
				return lowered;
			}
		}
		return null;
	}

	/**
		The lowered call `lowered` of `callee` when its value is discarded. Haxe
		`Array.push` returns the new length, so its value form is
		`array.push(x).length`. A statement drops that read and keeps Ruby's own
		`array.push(x)`. The static type of the receiver must be the Haxe `Array`,
		so an extern `push` keeps its call. Every other call is returned as it is.
	**/
	public static function discardValue(callee:TypedExpr, lowered:RubyExpr, isArrayReceiver:(TypedExpr, FieldAccess) -> Bool):RubyExpr {
		return switch [callee.expr, lowered] {
			case [
				TField(target, access),
				RubyCall(pushed = RubyCall(_, "push", [_]), "length", [])
			] if (fieldAccessRawName(access) == "push" && isArrayReceiver(target, access)):
				pushed;
			case _: lowered;
		}
	}

	/**
		`__resources__()` in `haxe.Resource`: the files of `--resource`, each as
		`[name, data]` with the data in Base64. It is read when the call is
		printed, so a compile server never writes the files of an earlier build.
		The names are sorted: the same build must give the same file.
	**/
	static function embeddedResources():RubyExpr {
		var resources = haxe.macro.Context.getResources();
		var names = [for (name in resources.keys()) name];
		names.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		return RubyArray([
			for (name in names)
				RubyArray([RubyString(name), RubyString(haxe.crypto.Base64.encode(resources.get(name)))])
		]);
	}

	/** The rows, in the order of the old matcher chain. **/
	function table(m:RubySpecialCallMatchers):Array<RubySpecialCallEntry> {
		return [
			call([Identifier("__ruby__")], m.rubyInjection),
			call([Unindexed], m.rubyExtensionExpr),
			call([Unindexed], m.rubyPatch),
			call([Unindexed], (callee, params) -> reflaxe.ruby.rails.RailsRoutePattern.call(callee, params, param -> host.compileParam([param], 0))),
			call([Unindexed],
				(callee, params) -> reflaxe.ruby.rails.RailsTranslationCalls.call(callee, params, param -> host.compileParam([param], 0), host.inView())),
			call([Identifier("__is__")],
				(_, params) -> host.hxrubyCall(RubyRuntimeHelper.IsOfType, [host.compileParam(params, 0), host.compileParam(params, 1)])),
			call([Identifier("__resources__")], (_, _) -> embeddedResources()),
			call(fields(ACTIVE_RECORD_RELATION_METHODS), m.activeRecordRelation),
			call([StaticOwner("rails.active_record.ProjectionRuntime")], m.activeRecordProjection),
			call([StaticOwner("rails.active_record.GroupRuntime")], m.activeRecordGroup),
			call([StaticOwner("rails.active_record.Sql"), StaticOwnerName("Sql_Impl_")], m.activeRecordSql),
			call(fields(STRING_METHODS), compileStringCall),
			call(fields(ARRAY_METHODS), compileArrayCall),
			call(fields(["notice", "alert", "noticeNow", "alertNow", "get", "set", "delete"]), m.actionControllerStore),
			call(fields(["get", "route"]), m.actionControllerParams),
			call([StaticOwner("rails.action_controller.ParamsRuntime")], m.actionControllerParamsRuntime),
			call([Field("head")], m.actionControllerResponse),
			call(fields(ACTIVE_STORAGE_ATTACHMENT_METHODS), m.activeStorage),
			call([Unindexed], m.actionCable),
			call(fields(["param", "add", "addUnchecked"]), m.actionMailer),
			staticCall([StaticOwner("String")], compileStringStaticCall),
			// The length of a Ruby String is its number of characters, so the loop of the std is not necessary.
			staticCall([StaticOwner("_UnicodeString.UnicodeString_Impl_")],
				(info, params) -> info.name == "get_length"
					&& params.length == 1 ? RubyCall(host.compileParam(params, 0), "length", []) : null),
			staticCall([
				StaticOwner("rails.test.Assert"),
				StaticOwner("rails.test.MembershipAssert"),
				StaticOwner("rails.test.TimeTravel"),
				StaticOwner("rails.test.ActionCableAssert"),
				StaticOwner("rails.test.ActiveJobAssert"),
				StaticOwner("rails.test.ActionMailerAssert"),
				StaticOwner("rails.test.Fixtures")
			], m.railsTestAssertion),
			staticCall([StaticOwner("rails.test.Request"), StaticOwner("rails.test.RequestParams")], m.railsTestRequest),
			{
				keys: [StaticOwner("rails.test.Dsl")],
				lower: site -> switch (site.info.name) {
					case "test" | "setup" | "teardown": m.railsTestDeclarationOutsideTests(site.info.name, site.callee.pos);
					case _: null;
				}
			},
			staticCall([StaticOwner("rails.ActionCable"), StaticField("named")], m.actionCableStatic),
			staticCall([StaticOwner("rails.turbo.TurboStreams"), StaticField("named")], m.turboStreams),
			staticCall([
				StaticOwner("rails.active_support.Notifications"),
				StaticOwner("rails.active_support.EventName")
			], m.activeSupportNotifications),
			staticCall([
				StaticOwner("rails.active_storage.Attachable"),
				StaticOwnerName("Attachable_Impl_"),
				StaticOwner("rails.active_storage.Attachables"),
				StaticOwnerName("Attachables_Impl_")
			].concat([for (name in ACTIVE_STORAGE_ATTACHMENT_METHODS) StaticField(name)]),
				m.activeStorageStatic),
			staticCall([StaticOwnerName("SignedId_Impl_")], m.activeStorageStatic),
			staticCall([StaticField("raise")], m.activeJobStatic),
			staticCall([
				StaticOwner("rails.action_mailer.Attachments"),
				StaticOwnerName("Attachments_Impl_"),
				StaticOwnerName("AttachmentsImpl"),
				StaticOwner("rails.action_mailer.AttachmentValue"),
				StaticOwnerName("AttachmentValue_Impl_")
			],
				m.actionMailerStatic),
			staticCall([StaticOwner("ruby.Symbol"), StaticOwnerName("Symbol_Impl_")], compileRubySymbolStaticCall),
			staticCall([StaticOwner("rails.action_controller.PermitSpec")], (info, params) -> switch (info.name) {
				case "field": m.railsPermitSpecField(params);
				case "nested": m.railsPermitSpecNested(params);
				case "object": m.railsPermitSpecObject(params);
				case _: null;
			}),
			staticCall([
				StaticOwner("Std"),
				StaticOwner("Reflect"),
				StaticOwner("Sys"),
				StaticOwner("StringTools")
			], compileStdStaticCall),
		];
	}

	static function call(keys:Array<RubySpecialCallKey>, matcher:RubyCallMatcher):RubySpecialCallEntry {
		return {keys: keys, lower: site -> matcher(site.callee, site.params)};
	}

	/** A row whose keys are all static keys, so its matcher always receives `info`. **/
	static function staticCall(keys:Array<RubySpecialCallKey>, matcher:RubyStaticCallMatcher):RubySpecialCallEntry {
		return {keys: keys, lower: site -> matcher(site.info, site.params)};
	}

	static function fields(names:Array<String>):Array<RubySpecialCallKey> {
		return [for (name in names) Field(name)];
	}

	function pick(candidates:Array<Int>, key:RubySpecialCallKey):Void {
		var bucket = buckets.get(bucketName(key));
		if (bucket == null) {
			return;
		}
		for (index in bucket) {
			if (candidates.indexOf(index) == -1) {
				candidates.push(index);
			}
		}
	}

	static function bucketName(key:RubySpecialCallKey):Null<String> {
		return switch (key) {
			case Identifier(name): "identifier " + name;
			case Field(name): "field " + name;
			case StaticOwner(path): "owner " + path;
			case StaticOwnerName(name): "owner name " + name;
			case StaticField(name): "static " + name;
			case Unindexed: null;
		}
	}

	/** The last segment of a type path: `Symbol_Impl_` for `ruby._Symbol.Symbol_Impl_`. **/
	static function ownerName(path:String):String {
		return path.substr(path.lastIndexOf(".") + 1);
	}

	/**
		`ruby.Symbol` conversions are `@:from`/`@:to` functions, so implicit String <-> Symbol
		casts arrive here as the same calls as the explicit `Symbol.of(...)`/`toString()`.
	**/
	function compileRubySymbolStaticCall(info:RubyStaticCallInfo, params:Array<TypedExpr>):Null<RubyExpr> {
		if (!isAbstract(info.owner, "ruby.Symbol")) {
			return null;
		}
		if (info.name == "of") {
			return host.compileRubySymbol(params);
		}
		if (info.name == "toString" && params.length == 1) {
			return RubyCall(host.compileExpr(params[0]), "to_s", []);
		}
		return null;
	}

	/** The Haxe `Std`, `Reflect`, `Sys`, and `StringTools` static functions. **/
	function compileStdStaticCall(info:RubyStaticCallInfo, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch [info.owner, info.name] {
			case ["Std", "string"]:
				host.compileRubyStringifyParam(params[0]);
			case ["Std", "is"] | ["Std", "isOfType"]:
				host.hxrubyCall(RubyRuntimeHelper.IsOfType, [host.compileParam(params, 0), host.compileTypeCheckParam(params, 1)]);
			case ["Std", "parseInt"]:
				host.hxrubyCall(RubyRuntimeHelper.ParseInt, [host.compileExpr(params[0])]);
			case ["Std", "parseFloat"]:
				host.hxrubyCall(RubyRuntimeHelper.ParseFloat, [host.compileExpr(params[0])]);
			case ["Reflect", name]:
				compileReflectCall(name, params, callOperands);
			case ["Sys", "println"]:
				RubyKernelCallLowering.println(params[0], host.compileRubyStringifyParam(params[0]), host.shadowedKernelNames(), host.isPortable());
			case ["Sys", "print"]:
				RubyKernelCallLowering.call("print", [host.compileRubyStringifyParam(params[0])], host.shadowedKernelNames());
			case ["Sys", "args"]:
				RubyRawExpr("ARGV");
			case ["Sys", "getEnv"]:
				RubyRawExpr("ENV[" + host.printParam(params, 0) + "]");
			case ["Sys", "putEnv"]:
				RubyRawExpr("ENV[" + host.printParam(params, 0) + "] = " + host.printParam(params, 1));
			case ["Sys", "getCwd"]:
				RubyRawExpr("Dir.pwd");
			case ["Sys", "setCwd"]:
				RubyRawExpr("Dir.chdir(" + host.printParam(params, 0) + ")");
			case ["Sys", "time"]:
				RubyRawExpr("Time.now.to_f");
			case ["Sys", "exit"]:
				RubyKernelCallLowering.call("exit", [host.compileParam(params, 0)], host.shadowedKernelNames());
			case ["StringTools", name = "trim" | "ltrim" | "rtrim"]:
				RubyStringLowering.trim(host.compileParam(params, 0), name != "rtrim", name != "ltrim", host.isPortable());
			case ["StringTools", "htmlEscape"]:
				rubyStringToolsHtmlEscape(params);
			case ["StringTools", "htmlUnescape"]:
				RubyRawExpr(printedReceiver(params, 0)
					+ ".to_s.gsub('&lt;', '<').gsub('&gt;', '>').gsub('&quot;', 34.chr).gsub('&#039;', 39.chr).gsub('&amp;', '&')");
			case ["StringTools", "isSpace"]:
				host.hxrubyCall(RubyRuntimeHelper.StringToolsIsSpace, [host.compileParam(params, 0), host.compileParam(params, 1)]);
			case ["StringTools", "lpad"]:
				host.hxrubyCall(RubyRuntimeHelper.StringToolsLpad, [
					host.compileParam(params, 0),
					host.compileParam(params, 1),
					host.compileParam(params, 2)
				]);
			case ["StringTools", "rpad"]:
				host.hxrubyCall(RubyRuntimeHelper.StringToolsRpad, [
					host.compileParam(params, 0),
					host.compileParam(params, 1),
					host.compileParam(params, 2)
				]);
			case ["StringTools", "replace"]:
				rubyStringToolsReplace(params);
			case ["StringTools", "startsWith"]:
				RubyCall(host.compileParam(params, 0), "start_with?", [host.compileParam(params, 1)]);
			case ["StringTools", "endsWith"]:
				RubyCall(host.compileParam(params, 0), "end_with?", [host.compileParam(params, 1)]);
			case ["StringTools", "contains"]:
				RubyCall(host.compileParam(params, 0), "include?", [host.compileParam(params, 1)]);
			case ["StringTools", "hex"]:
				rubyStringToolsHex(params);
			case ["StringTools", "urlEncode"]:
				RubyStringLowering.urlEncode(host.compileParam(params, 0));
			case ["StringTools", "urlDecode"]:
				RubyStringLowering.urlDecode(host.compileParam(params, 0));
			case ["StringTools", "fastCodeAt"]:
				var loopRead = RubyStringLoopLowering.read("fastCodeAt", params[0], params.slice(1));
				loopRead ?? host.hxrubyCall(RubyRuntimeHelper.StringToolsFastCodeAt, [host.compileParam(params, 0), host.compileParam(params, 1)]);
			case ["StringTools", "isEof"]:
				host.hxrubyCall(RubyRuntimeHelper.StringToolsIsEof, [host.compileParam(params, 0)]);
			case ["StringTools", "iterator"]:
				host.hxrubyCall(RubyRuntimeHelper.NativeIterator, [RubyCall(host.compileParam(params, 0), "codepoints", [])]);
			case ["StringTools", "keyValueIterator"]:
				host.hxrubyCall(RubyRuntimeHelper.KeyValueIterator, [RubyCall(host.compileParam(params, 0), "codepoints", [])]);
			case _:
				null;
		}
	}

	function rubyStringToolsHtmlEscape(params:Array<TypedExpr>):RubyExpr {
		return RubyStringLowering.htmlEscape(host.compileParam(params, 0), params.length > 1 ? host.compileParam(params, 1) : null,
			host.allocateSyntheticLocalName);
	}

	/** The printed Ruby of argument `index` for text that continues with `.name`. **/
	function printedReceiver(params:Array<TypedExpr>, index:Int):String {
		return RubyPrecedence.groupText(host.printParam(params, index), Primary);
	}

	/**
		`StringTools.replace(subject, needle, by)`. The general form is a lambda
		that tests for an empty needle at run time. With a non-empty literal
		needle and a literal replacement, the test is decided here and the call
		is a plain `subject.to_s.gsub(needle, by)` (see `RubyStringLowering`).
	**/
	function rubyStringToolsReplace(params:Array<TypedExpr>):RubyExpr {
		var needle = RubyMetadataLiterals.typedStringLiteral(params[1]);
		var by = RubyMetadataLiterals.typedStringLiteral(params[2]);
		if (needle != null && needle != "" && by != null) {
			var subject = host.compileParam(params, 0);
			return RubyStringLowering.replaceLiteral(subject.match(RubyString(_)) ? subject : RubyMember(subject, "to_s"), needle, by);
		}
		return
			RubyRawExpr("(->(string, needle, by) { needle.empty? ? (by.empty? ? string : string.each_char.to_a.join(by)) : string.gsub(needle) { by } }).call("
			+ printedReceiver(params, 0)
			+ ".to_s, "
			+ printedReceiver(params, 1)
			+ ".to_s, "
			+ printedReceiver(params, 2)
			+ ".to_s)");
	}

	function rubyStringToolsHex(params:Array<TypedExpr>):RubyExpr {
		var digits = params.length > 1 ? host.printParam(params, 1) : "nil";
		return RubyRawExpr("(->(value, digits) { out = (value.to_i & 0xffffffff).to_s(16).upcase; digits.nil? ? out : out.rjust(digits.to_i, '0') }).call("
			+ host.printParam(params, 0)
			+ ", "
			+ digits
			+ ")");
	}

	/** `Reflect` claims every name: a name without a lowering is `nil`. **/
	function compileReflectCall(name:String, params:Array<TypedExpr>, operands:RubyMemberOperands):RubyExpr {
		var param = index -> index < params.length ? operands.compile(params[index]) : RubyNil;
		return switch name {
			case "hasField":
				host.hxrubyCall(RubyRuntimeHelper.ReflectHasField, [param(0), param(1)]);
			case "field":
				host.hxrubyCall(RubyRuntimeHelper.ReflectField, [param(0), param(1)]);
			case "setField":
				host.hxrubyCall(RubyRuntimeHelper.ReflectSetField, [param(0), param(1), param(2)]);
			case "getProperty":
				host.hxrubyCall(RubyRuntimeHelper.ReflectGetProperty, [param(0), param(1)]);
			case "setProperty":
				host.hxrubyCall(RubyRuntimeHelper.ReflectSetProperty, [param(0), param(1), param(2)]);
			case "callMethod":
				host.hxrubyCall(RubyRuntimeHelper.ReflectCallMethod, [param(0), param(1), param(2)]);
			case "fields":
				host.hxrubyCall(RubyRuntimeHelper.ReflectFields, [param(0)]);
			case "isFunction":
				host.hxrubyCall(RubyRuntimeHelper.ReflectIsFunction, [param(0)]);
			case "compare":
				host.hxrubyCall(RubyRuntimeHelper.ReflectCompare, [param(0), param(1)]);
			case "compareMethods":
				host.hxrubyCall(RubyRuntimeHelper.ReflectCompareMethods, [param(0), param(1)]);
			case "isObject":
				host.hxrubyCall(RubyRuntimeHelper.ReflectIsObject, [param(0)]);
			case "isEnumValue":
				host.hxrubyCall(RubyRuntimeHelper.ReflectIsEnumValue, [param(0)]);
			case "deleteField":
				host.hxrubyCall(RubyRuntimeHelper.ReflectDeleteField, [param(0), param(1)]);
			case "copy":
				host.hxrubyCall(RubyRuntimeHelper.ReflectCopy, [param(0)]);
			case "makeVarArgs":
				host.hxrubyCall(RubyRuntimeHelper.ReflectMakeVarArgs, [param(0)]);
			case _:
				RubyNil;
		}
	}

	/**
		The Haxe `Array` members. The receiver is lowered only after the name has
		chosen a lowering; `reverse` prints the receiver itself and does not lower
		it first.
	**/
	function compileArrayCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(fieldTarget, access) if (host.isArrayReceiverFieldAccess(fieldTarget, access)):
				lowerArrayMember(fieldAccessRawName(access), fieldTarget, params, callOperands);
			case _:
				null;
		}
	}

	/** The Haxe `Array` member `name` of `target`, for a call and for the lambda of a method value. **/
	function lowerArrayMember(name:String, target:TypedExpr, params:Array<TypedExpr>, operands:RubyMemberOperands):Null<RubyExpr> {
		if (name == "reverse") {
			return RubyRawExpr("(" + RubyPrecedence.groupText(operands.print(target), Primary) + ".reverse!; nil)");
		}
		if (ARRAY_METHODS.indexOf(name) == -1) {
			return null;
		}
		var receiver = operands.compile(target);
		var param = index -> index < params.length ? operands.compile(params[index]) : RubyNil;
		return switch (name) {
			case "concat":
				RubyBinary("+", receiver, param(0));
			case "join": host.isPortable() || !RubyStringConcatSemantics.joinKeepsRubyText(target) ? host.hxrubyCall(RubyRuntimeHelper.ArrayJoin,
					[receiver, param(0)]) : RubyCall(receiver, "join", [param(0)]);
			case "push":
				RubyCall(RubyCall(receiver, "push", [param(0)]), "length", []);
			case "slice":
				host.hxrubyCall(RubyRuntimeHelper.ArraySlice, [receiver, param(0), param(1)]);
			case "sort":
				host.hxrubyCall(RubyRuntimeHelper.ArraySort, [receiver, param(0)]);
			case "splice":
				host.hxrubyCall(RubyRuntimeHelper.ArraySplice, [receiver, param(0), param(1)]);
			case "toString":
				host.hxrubyCall(RubyRuntimeHelper.Stringify, [RubyCall(receiver, ARRAY_TO_ARY, [])]);
			case "insert":
				host.hxrubyCall(RubyRuntimeHelper.ArrayInsert, [receiver, param(0), param(1)]);
			case "remove":
				host.hxrubyCall(RubyRuntimeHelper.ArrayRemove, RubyEqualityLowering.searchArguments(target, params[0], [receiver, param(0)]));
			case "contains":
				RubyEqualityLowering.contains(target, params[0], receiver, param(0), host.markCoreRuntimeUse);
			case "indexOf":
				host.hxrubyCall(RubyRuntimeHelper.ArrayIndexOf, RubyEqualityLowering.searchArguments(target, params[0], [receiver, param(0), param(1)]));
			case "lastIndexOf":
				host.hxrubyCall(RubyRuntimeHelper.ArrayLastIndexOf, RubyEqualityLowering.searchArguments(target, params[0], [receiver, param(0), param(1)]));
			case "copy":
				RubyCall(RubyCall(receiver, ARRAY_TO_ARY, []), "dup", []);
			case "map":
				compileNativeArrayTransform(receiver, "map", params[0], operands);
			case "filter":
				compileNativeArrayTransform(receiver, "select", params[0], operands);
			case "resize":
				host.hxrubyCall(RubyRuntimeHelper.ArrayResize, [receiver, param(0)]);
			case "keyValueIterator":
				host.hxrubyCall(RubyRuntimeHelper.KeyValueIterator, [receiver]);
			case _:
				null;
		}
	}

	/**
		Lowers behavior-preserving Haxe Array transforms to native Ruby blocks.

		Ruby `Array#map` and `Array#select` have the same new-array, element-order,
		and one-callback-per-element contract used by Haxe `map` and `filter`.
		Tail-safe inline functions therefore become ordinary Ruby blocks. Stored
		functions and inline callbacks with a non-tail Haxe `return` remain strict
		Ruby lambdas passed with `&`; otherwise Ruby's block-local `return` rules
		could incorrectly exit the enclosing generated method.
	**/
	function compileNativeArrayTransform(receiver:RubyExpr, method:String, callback:TypedExpr, operands:RubyMemberOperands):RubyExpr {
		if (operands.block != null && callback.expr.match(TFunction(_)) && !RubyBlockSemantics.inlineFunctionNeedsLambda(callback)) {
			return RubyCallableCall(receiver, method, [], operands.block(callback));
		}
		return RubyCallableCall(receiver, method, [RubyBlockPassArgument(operands.compile(callback))]);
	}

	/**
		The lowering of a String, Array, or `String.fromCharCode` call whose
		operands the caller supplies, or null for every other call.

		The HHX template printer writes the text of its operands itself (a partial
		local, an inlined view helper), so it cannot send such a call through
		`compileExpr`. It reads the member lowering here instead, and a template
		and ordinary code give one call the same Ruby.
	**/
	public function memberCall(callee:TypedExpr, params:Array<TypedExpr>, operands:RubyMemberOperands):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(_, FStatic(ownerRef, field)):
				ownerRef.toString() == "String" ? lowerStringStatic(field.get().name, params, operands) : null;
			case TField(target, access) if (host.isStringExpr(target) || isStringFieldAccess(access)):
				lowerStringMember(fieldAccessRawName(access), target, params, operands);
			case TField(target, access) if (host.isArrayReceiverFieldAccess(target, access)):
				lowerArrayMember(fieldAccessRawName(access), target, params, operands);
			case _:
				null;
		}
	}

	function compileStringCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			// A character read in a loop that `RubyStringLoopLowering` lowers is its block parameter.
			case TField(target, access) if (host.isStringExpr(target) || isStringFieldAccess(access)):
				RubyStringLoopLowering.read(fieldAccessRawName(access), target,
					params) ?? lowerStringMember(fieldAccessRawName(access), target, params, callOperands);
			case _:
				null;
		}
	}

	/**
		The Haxe `String` member `name` of `target`, for a call and for the lambda
		of a method value. The text helpers take the receiver and then the
		arguments of the call, an optional one included when it is given.
	**/
	function lowerStringMember(name:String, target:TypedExpr, params:Array<TypedExpr>, operands:RubyMemberOperands):Null<RubyExpr> {
		var helper = switch [name, params.length] {
			case ["substr", 1 | 2]: RubyRuntimeHelper.StringSubstr;
			case ["charAt", 1]: RubyRuntimeHelper.StringCharAt;
			case ["charCodeAt", 1]: RubyRuntimeHelper.StringCharCodeAt;
			case ["indexOf", 1 | 2]: RubyRuntimeHelper.StringIndexOf;
			case ["lastIndexOf", 1 | 2]: RubyRuntimeHelper.StringLastIndexOf;
			case ["split", 1]: RubyRuntimeHelper.StringSplit;
			case ["substring", 1 | 2]: RubyRuntimeHelper.StringSubstring;
			case _: null;
		}
		if (helper != null) {
			return host.hxrubyCall(helper, [operands.compile(target)].concat([for (param in params) operands.compile(param)]));
		}
		var method = switch [name, params.length] {
			case ["toUpperCase", 0]: "upcase";
			case ["toLowerCase", 0]: "downcase";
			case ["toString", 0]: STRING_TO_STRING;
			case _: null;
		}
		return method == null ? null : RubyCall(operands.compile(target), method, []);
	}

	function compileStringStaticCall(info:RubyStaticCallInfo, params:Array<TypedExpr>):Null<RubyExpr> {
		return info.owner == "String" ? lowerStringStatic(info.name, params, callOperands) : null;
	}

	function lowerStringStatic(name:String, params:Array<TypedExpr>, operands:RubyMemberOperands):Null<RubyExpr> {
		return switch name {
			case "fromCharCode" if (params.length == 1):
				// The 65.0 of a JSON text is an Int in Haxe. `to_i` would also accept nil.
				var code = operands.print(params[0]);
				RubyRawExpr((RubyDynamicValueSemantics.isDynamic(params[0]) ? "Integer(" + code + ")" : "(" + code + ")") + ".chr(Encoding::UTF_8)");
			case _:
				null;
		}
	}

	/**
		The Ruby method of Haxe `String.toString`, for a call and for a method
		value.

		Haxe gives the String itself, and a null receiver fails. Ruby
		`String#to_str` returns the receiver (the same object), and nil has no
		`to_str`, so a null receiver raises `NoMethodError`, as every other String
		method does here. `to_s` would give empty text for nil, and the bare
		receiver would give nil.
	**/
	static inline final STRING_TO_STRING = "to_str";

	/**
		The Ruby method that reads the receiver of Array `copy` and `toString`.

		Haxe fails on a null receiver. Ruby `Array#to_ary` returns the receiver
		(the same object), and nil has no `to_ary`, so a null Array raises
		`NoMethodError`, as `push` and the other Array members do here. Without
		it `nil.dup` gives nil and `HXRuby.stringify(nil)` gives `null`.
	**/
	static inline final ARRAY_TO_ARY = "to_ary";

	/** The receiver placeholder of the lowering that `methodValue` reads to choose a shape. It is never printed. **/
	static inline final RECEIVER_PROBE = "receiver";

	/** The parameter placeholders of that lowering, `argument0` and on. **/
	static inline final PARAMETER_PROBE = "argument";

	/**
		The method value of a String or Array member that this table lowers, such
		as `s.charAt` or `a.push`, or null for every other member (`a.pop` stays
		`a.method(:pop)`).

		Haxe binds the receiver when the value is taken, and calling the value
		does what calling the member does. The value is therefore built from the
		lowering of the call, with a placeholder for the receiver and one for each
		parameter:

		- When the lowering calls one Ruby method on the receiver with each
		  parameter in order, and no parameter is optional, the value is that
		  method bound to the receiver: `s.toUpperCase` is `s.method(:upcase)`,
		  `s.toString` is `s.method(:to_str)`, and `a.contains` on an
		  `Array<Int>` is `a.method(:include?)`. Ruby binds the receiver when the
		  value is taken, and raises there for nil.
		- Otherwise the value is a lambda around the lowering, made in a block
		  that receives the receiver: `s.charAt` is
		  `s.then { |string| HXRuby.method_value(string, :charAt, ->(index) { HXRuby.string_char_at(string, index) }) }`.
		  The receiver is evaluated once, when the value is taken, and the block
		  parameter is a new binding each time the block runs, so a later
		  assignment to `s`, or the next turn of a loop, does not change a value
		  already taken. `HXRuby.method_value` keeps the receiver and the member
		  on the lambda, so `compareMethods` of `Reflect` finds two values of one
		  member of one receiver equal, as Haxe and a Ruby Method do. On a null
		  receiver, calling the value raises, as the call does: `a.copy` is
		  `->() { array.to_ary.dup }` in such a block, and each text helper reads
		  its receiver with `to_str`.

		An optional parameter of the lambda defaults to nil: each lowering here
		gives the same result for an omitted optional argument and for nil, as
		the helpers in `runtime/hxruby/core.rb` do.

		`iterator` is not in the table, because `RubyCompiler` lowers every
		`x.iterator()` call to `HXRuby.iterator(x)`; the method value of an Array
		calls the same helper.
	**/
	public function methodValue(target:TypedExpr, access:FieldAccess, functionType:Type):Null<RubyExpr> {
		var name = fieldAccessRawName(access);
		var isString = host.isStringExpr(target) || isStringFieldAccess(access);
		var lower:Null<RubyMemberLowering> = null;
		if (isString && STRING_METHODS.contains(name)) {
			lower = (receiver, params, operands) -> lowerStringMember(name, receiver, params, operands);
		} else if (!isString && name == "iterator" && host.isArrayReceiverFieldAccess(target, access)) {
			lower = (receiver, _, operands) -> host.hxrubyCall(RubyRuntimeHelper.Iterator, [operands.compile(receiver)]);
		} else if (!isString && host.isArrayReceiverFieldAccess(target, access)) {
			lower = (receiver, params, operands) -> lowerArrayMember(name, receiver, params, operands);
		}
		var args = functionArguments(functionType);
		if (lower == null || args == null) {
			return null;
		}
		var probe = lower(placeholder(RECEIVER_PROBE, target), placeholders([for (index in 0...args.length) PARAMETER_PROBE + index], args, target),
			localOperands);
		if (probe == null) {
			return null;
		}
		var rubyMethod = boundRubyMethod(probe, args);
		if (rubyMethod != null) {
			return RubyCall(host.compileExpr(target), "method", [RubySymbol(rubyMethod)]);
		}
		var receiver = host.compileExpr(target);
		return host.syntheticBlockParameters([isString ? "string" : "array"].concat([for (arg in args) parameterBase(arg)]), names -> {
			var parameterNames = names.slice(1);
			var body = lower(placeholder(names[0], target), placeholders(parameterNames, args, target), localOperands);
			var value = host.hxrubyCall(RubyRuntimeHelper.MethodValue, [RubyLocal(names[0]), RubySymbol(name), lambda(parameterNames, args, body)]);
			RubyCallableCall(receiver, "then", [], {args: [names[0]], body: [RubyExprStatement(value)]});
		});
	}

	/**
		The method value of a static function that this table lowers and whose
		owner has no Ruby class to take it from, or null. `String` is Ruby's own
		String, which has no `fromCharCode`, and `Reflect` is `@:rubyNoEmit`. The
		value is a lambda around the lowering of the call, kept by
		`HXRuby.method_value` under its full name with no receiver:
		`String.fromCharCode` is
		`HXRuby.method_value(nil, :"String.fromCharCode", ->(code) { (code).chr(Encoding::UTF_8) })`.
		`Std`, `Sys`, and `StringTools` are std classes whose methods hold the
		same lowerings, so `Std.string` stays `Std.method(:string)`.
	**/
	public function staticMethodValue(owner:ClassType, field:ClassField, functionType:Type):Null<RubyExpr> {
		var name = field.name;
		var ownerName = fullTypeName(owner.pack, owner.name);
		// Haxe inlines direct sys calls but leaves a method reference as a static field.
		// Lower the same typed function as a lambda so default arguments and native
		// operations stay with the std implementation. Keep the method identity for comparison.
		if (RubyErasedTypes.isSysFacade(owner) && field.kind.match(FMethod(MethInline))) {
			var body = field.expr();
			if (body != null && body.expr.match(TFunction(_))) {
				return host.hxrubyCall(RubyRuntimeHelper.MethodValue, [RubyNil, RubySymbol(ownerName + "." + name), host.compileExpr(body)]);
			}
		}
		var lower:Null<RubyMemberLowering> = switch (ownerName) {
			case "String": (_, params, operands) -> lowerStringStatic(name, params, operands);
			case "Reflect": (_, params, operands) -> compileReflectCall(name, params, operands);
			case _: null;
		}
		var args = functionArguments(functionType);
		if (lower == null
			|| args == null
			|| lower(null, placeholders([for (index in 0...args.length) PARAMETER_PROBE + index], args, null), localOperands) == null) {
			return null;
		}
		var member = ownerName + "." + name;
		return host.syntheticBlockParameters([for (arg in args) parameterBase(arg)], names -> host.hxrubyCall(RubyRuntimeHelper.MethodValue, [
			RubyNil,
			RubySymbol(member),
			lambda(names, args, lower(null, placeholders(names, args, null), localOperands))
		]));
	}

	static function functionArguments(functionType:Type):Null<Array<{name:String, opt:Bool, t:Type}>> {
		return switch (TypeTools.follow(functionType)) {
			case TFun(args, _): args;
			case _: null;
		}
	}

	/** The Ruby base name of a lambda parameter: the Haxe parameter name, or `value` for an unnamed one. **/
	static function parameterBase(arg:{name:String, opt:Bool, t:Type}):String {
		return arg.name == "" ? "value" : arg.name;
	}

	/**
		A placeholder operand that names the Ruby local `name`. It has the static
		type of the operand it stands for, so a lowering that reads that type
		(the equality of `indexOf`, the Ruby `join` of `ruby_first`) decides as
		it does for a call. `localOperands` reads it as the local.
	**/
	static function placeholder(name:String, typed:TypedExpr):TypedExpr {
		return {expr: TIdent(name), t: typed.t, pos: typed.pos};
	}

	static function placeholders(names:Array<String>, args:Array<{name:String, opt:Bool, t:Type}>, context:Null<TypedExpr>):Array<TypedExpr> {
		var pos = context == null ? haxe.macro.Context.currentPos() : context.pos;
		return [
			for (index in 0...names.length)
				{expr: TIdent(names[index]), t: args[index].t, pos: pos}
		];
	}

	/** The local that a placeholder names. Only `methodValue` and `staticMethodValue` read operands this way, and each operand there is a placeholder. **/
	static function placeholderName(expr:TypedExpr):String {
		return switch (expr.expr) {
			case TIdent(name): name;
			case _: haxe.macro.Context.error("Internal Ruby method-value lowering error: an operand is not a placeholder.", expr.pos);
		}
	}

	/** The Ruby method that `probe` calls on the receiver placeholder with each parameter placeholder in order, or null. **/
	static function boundRubyMethod(probe:RubyExpr, args:Array<{name:String, opt:Bool, t:Type}>):Null<String> {
		return switch (probe) {
			case RubyCall(RubyLocal(RECEIVER_PROBE), method, callArgs) if (callArgs.length == args.length && !Lambda.exists(args, arg -> arg.opt)):
				for (index in 0...callArgs.length) {
					if (!isLocalNamed(callArgs[index], PARAMETER_PROBE + index)) {
						return null;
					}
				}
				method;
			case _:
				null;
		}
	}

	static function isLocalNamed(expr:RubyExpr, name:String):Bool {
		return switch (expr) {
			case RubyLocal(local): local == name;
			case _: false;
		}
	}

	static function lambda(names:Array<String>, args:Array<{name:String, opt:Bool, t:Type}>, body:RubyExpr):RubyExpr {
		var parameters:Array<RubyMethodParameter> = [
			for (index in 0...names.length)
				args[index].opt ? RubyOptionalParameter(names[index], RubyNil) : RubyRequiredParameter(names[index])
		];
		var statements:Array<RubyStatement> = [RubyExprStatement(body)];
		return RubyCallableLambda(parameters, statements);
	}

	/**
		A member of the String class, as in a `Null<String>` receiver, called or
		taken as a method value. An untyped receiver is not one: its value decides
		at run time.
	**/
	static function isStringFieldAccess(access:FieldAccess):Bool {
		var owner = switch (access) {
			case FInstance(classRef, _, _): classRef.get();
			case FClosure(closureOwner, _) if (closureOwner != null): closureOwner.c.get();
			case _: null;
		}
		return owner != null && fullTypeName(owner.pack, owner.name) == "String";
	}
}
#end
