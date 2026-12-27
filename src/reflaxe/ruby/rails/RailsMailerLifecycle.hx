package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import reflaxe.data.ClassVarData;
import reflaxe.ruby.ast.RubyStringLiteral;
import reflaxe.ruby.ast.RubySymbolLiteral.rubySymbolLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fullTypeName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyMemberNames;
import reflaxe.ruby.naming.RubyNaming;
import rails.macros.RailsDiagnosticCodes;

using reflaxe.helpers.ClassFieldHelper;

/**
	Lowers the ActionMailer class macros of a `@:railsMailer` class to Ruby
	lines (haxe_ruby-5ef1.49).

	The source is `static final lifecycle = { defaults({...}); beforeAction(...);
	afterAction(...); aroundAction(...); beforeDeliver(...); rescueFrom(...); }`. The `rails.macros.MailerDsl` macros
	check every reference and value against the mailer and rewrite the block
	into `rails.action_mailer.LifecycleDecl` marker calls whose arguments are
	literals. This module reads the markers back, in source order, into
	`default`, `before_action`, `before_deliver`, `rescue_from`, and the other
	callback lines, and the root emits no Ruby for the field itself.

	A method name becomes the Ruby name that the compiler gives the method
	(`@:native`, else `RubyMemberNames`), so a callback such as
	`@:native("add_terms!")` keeps its Ruby name.
	A header value is written with `RubyStringLiteral.quote`, so it cannot
	interpolate. A header that two `defaults` declarations set is a compile
	error (RHX2032): Rails would keep the later value in silence.

	Every input is a literal, so the module lowers no expression and keeps no
	state. It has no dependency on `RubyCompiler`. A mailer without the field
	emits what it emitted before.
**/
class RailsMailerLifecycle {
	/** True for the `lifecycle` declaration field, which the root must not emit as a Ruby member. **/
	public static function isLifecycleField(field:ClassVarData):Bool {
		return field.field.name == "lifecycle";
	}

	/**
		The class-macro lines of the `lifecycle` field of `classType`, in source
		order. No lines when the mailer declares no such field. A field that is
		not static, has no initializer, or holds anything other than `MailerDsl`
		declarations is a compile error.
	**/
	public static function lines(classType:ClassType, varFields:Array<ClassVarData>):Array<String> {
		var lifecycle:Null<ClassVarData> = null;
		for (field in varFields) {
			if (isLifecycleField(field)) {
				lifecycle = field;
			}
		}
		if (lifecycle == null) {
			return [];
		}
		if (!lifecycle.isStatic) {
			Context.error("Rails mailer lifecycle must be static: `static final lifecycle = { ... }`.", lifecycle.field.pos);
			return [];
		}
		var expr = lifecycle.field.expr();
		if (expr == null) {
			Context.error("Rails mailer lifecycle must have a block initializer: `static final lifecycle = { ... }`.", lifecycle.field.pos);
			return [];
		}
		var lines:Array<String> = [];
		var headers:Array<String> = [];
		for (entry in entries(expr)) {
			switch (unwrapTypedExpr(entry).expr) {
				case TCall(callee, params) if (isMarker(callee, "callback") && params.length == 4):
					lines.push(callbackKind(params[0])
						+ " "
						+ rubySymbolLiteral(rubyMethodName(classType, stringValue(params[1])))
						+ actionOptions(classType, "only", params[2])
						+ actionOptions(classType, "except", params[3]));
				case TCall(callee, params) if (isMarker(callee, "defaults") && params.length == 1):
					lines.push("default " + [
						for (header in arrayValues(params[0]))
							headerOption(classType, header, headers)
					].join(", "));
				case TCall(callee, params) if (isMarker(callee, "rescue") && params.length == 2):
					lines.push("rescue_from "
						+ exceptionConstant(params[0])
						+ ", with: "
						+ rubySymbolLiteral(rubyMethodName(classType, stringValue(params[1]))));
				case _:
					Context.error("Rails mailer lifecycle entries must be declarations of rails.macros.MailerDsl, such as defaults, beforeAction, beforeDeliver, or rescueFrom.",
						entry.pos);
			}
		}
		return lines;
	}

	static function entries(expr:TypedExpr):Array<TypedExpr> {
		var unwrapped = unwrapTypedExpr(expr);
		return switch (unwrapped.expr) {
			case TBlock(entries):
				entries;
			case TArrayDecl(values) if (values.length == 0):
				[];
			// Haxe reduces a block with one expression to that expression, as for
			// the controller and job lifecycles.
			case TCall(_, _):
				[unwrapped];
			case _:
				Context.error("Rails mailer lifecycle must be a Haxe block: `static final lifecycle = { beforeAction(...); defaults({...}); }`.",
					unwrapped.pos);
				[];
		}
	}

	/** One `key: value` option of a `default` line; `seen` holds the headers set so far. **/
	static function headerOption(classType:ClassType, header:TypedExpr, seen:Array<String>):String {
		return switch (unwrapTypedExpr(header).expr) {
			case TCall(callee, params) if (isMarker(callee, "computed") && params.length == 2):
				// Rails runs the lambda on the mailer object, for each message.
				headerName(header, params[0], seen)
				+ ": -> { "
				+ rubyMethodName(classType, stringValue(params[1]))
				+ "() }";
			case TCall(callee, params) if (isMarker(callee, "header") && params.length == 3):
				var name = headerName(header, params[0], seen);
				var values = [
					for (value in arrayValues(params[1]))
						RubyStringLiteral.quote(stringValue(value))
				];
				var list = switch (unwrapTypedExpr(params[2]).expr) {
					case TConst(TBool(value)): value;
					case _: false;
				}
				name + ": " + (list ? "[" + values.join(", ") + "]" : values.join(""));
			case _:
				Context.error("Rails mailer defaults must be produced by rails.macros.MailerDsl.defaults.", header.pos);
				"";
		}
	}

	static function headerName(header:TypedExpr, value:TypedExpr, seen:Array<String>):String {
		var name = stringValue(value);
		if (!~/^[a-z][a-z0-9_]*$/.match(name)) {
			Context.error("Rails mailer defaults header \"" + name + "\" is not a Rails header option name.", header.pos);
		}
		if (seen.indexOf(name) != -1) {
			Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MAILER_DEFAULT_INVALID)
				+ "defaults sets the header \""
				+ name
				+ "\" a second time. Rails would keep the later value: set each header in one place.",
				header.pos);
		}
		seen.push(name);
		return name;
	}

	/** The constant is emitted as code, so only a constant path passes. **/
	static function exceptionConstant(expr:TypedExpr):String {
		var constant = stringValue(expr);
		if (!~/^[A-Z][A-Za-z0-9_]*(::[A-Z][A-Za-z0-9_]*)*$/.match(constant)) {
			Context.error("Rails mailer rescueFrom exception \"" + constant + "\" is not a Ruby constant path.", expr.pos);
		}
		return constant;
	}

	/** The Rails class macro of a callback marker; the name is emitted as code, so only the known kinds pass. **/
	static function callbackKind(expr:TypedExpr):String {
		var kind = stringValue(expr);
		return switch (kind) {
			case "before_action" | "after_action" | "around_action" | "before_deliver" | "after_deliver" | "around_deliver":
				kind;
			case _:
				Context.error("Unsupported Rails mailer lifecycle callback \""
					+ kind
					+ "\". Use beforeAction, afterAction, aroundAction, beforeDeliver, afterDeliver, or aroundDeliver.",
					expr.pos);
				"before_action";
		}
	}

	static function actionOptions(classType:ClassType, option:String, expr:TypedExpr):String {
		var actions = [
			for (value in arrayValues(expr))
				rubySymbolLiteral(rubyMethodName(classType, stringValue(value)))
		];
		return actions.length == 0 ? "" : ", " + option + ": [" + actions.join(", ") + "]";
	}

	/**
		The Ruby name of the instance method `haxeName` of the mailer or a
		superclass: its `@:native` name, else the name that `RubyMemberNames`
		allocates, which is the one the compiler emits for the method.
	**/
	static function rubyMethodName(classType:ClassType, haxeName:String):String {
		var current:Null<ClassType> = classType;
		while (current != null) {
			for (field in current.fields.get()) {
				// Haxe renames a `@:native` field to its native name and keeps the
				// source name in `@:realPath`; the markers carry the source name.
				if (field.getHaxeName() == haxeName) {
					return RubyMemberNames.nativeNameOf(field.meta) ?? RubyMemberNames.lookup(classType, field.name) ?? RubyNaming.toMethodName(haxeName);
				}
			}
			current = current.superClass == null ? null : RubyTypeSnapshots.classOf(current.superClass.t);
		}
		return RubyMemberNames.lookup(classType, haxeName) ?? RubyNaming.toMethodName(haxeName);
	}

	static function isMarker(expr:TypedExpr, name:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FStatic(classRef, fieldRef)): fullTypeName(RubyTypeSnapshots.classOf(classRef).pack,
					RubyTypeSnapshots.classOf(classRef).name) == "rails.action_mailer.LifecycleDecl" && fieldRef.toString() == name;
			case _:
				false;
		}
	}

	static function arrayValues(expr:TypedExpr):Array<TypedExpr> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				values;
			case _:
				Context.error("Rails mailer lifecycle marker values must be array literals.", expr.pos);
				[];
		}
	}

	static function stringValue(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _:
				Context.error("Rails mailer lifecycle marker values must be string literals.", expr.pos);
				"";
		}
	}
}
#end
