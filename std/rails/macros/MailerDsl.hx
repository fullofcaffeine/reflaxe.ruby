package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyNaming;
import rails.macros.RailsDiagnosticCodes;
#else
import haxe.macro.Expr;
#end

/**
	Typed ActionMailer lifecycle declarations.

	ActionMailer's class macros live in the class body, but Haxe class bodies
	cannot contain naked function calls. RailsHx therefore uses the contextual
	static block of controllers and jobs:

	```haxe
	import rails.macros.MailerDsl.*;

	@:railsMailer
	class UserMailer extends rails.action_mailer.Base {
		static final lifecycle = {
			defaults({from: "team@example.test", replyTo: "reply@example.test"});
			beforeAction(attachTerms);
			aroundAction(instrumentAction, {only: [welcomeFromParams]});
			beforeDeliver(skipUnsubscribed);
			rescueFrom(SmtpBusy, noteBusyServer);
		};
	}
	```

	Each call checks its references against the mailer at compile time and
	expands to a `rails.action_mailer.LifecycleDecl` marker call with literal
	arguments. The Ruby compiler reads the markers only in the `lifecycle`
	field of a `@:railsMailer` class and erases the field into the Rails class
	macros `default`, `before_action`, `after_action`, `around_action`,
	`before_deliver`, `after_deliver`, `around_deliver`, and `rescue_from`.
	`mailViews` is not a declaration: a mail action calls it.

	The checks (RHX2031 for references, RHX2032 for defaults):

	- A callback is a private instance method of the mailer or of a Haxe
	  superclass. ActionMailer makes every public instance method a mail
	  action, so a public callback would also be an action.
	- Before and after callbacks take no arguments, because Rails calls them
	  without any. An around callback has `@:rubyBlockArg` and one `Void->Void`
	  argument: Rails passes the action or the delivery as a block, and calling
	  the argument lowers to `yield`.
	- `only`/`except` name public instance methods of the mailer, which are
	  its mail actions. Delivery callbacks take no options, because Rails
	  ignores `only` and `except` there.
	- A `rescueFrom` method takes no argument, or the exception.
	- `defaults` keys are the typed header options of `MailDefaults`, each
	  set once. A value is known at compile time, or it is a private method
	  that Rails calls for each message.
**/
class MailerDsl {
	/** `before_action`: runs `handler` before each mail action, for setup that every message needs. **/
	public static macro function beforeAction(handler:Expr, ?options:Expr):Expr {
		return callback("before_action", "beforeAction", handler, options);
	}

	/** `after_action`: runs `handler` after each mail action, when the message is built. **/
	public static macro function afterAction(handler:Expr, ?options:Expr):Expr {
		return callback("after_action", "afterAction", handler, options);
	}

	/** `around_action`: runs `handler` with the mail action as its block argument. **/
	public static macro function aroundAction(handler:Expr, ?options:Expr):Expr {
		return callback("around_action", "aroundAction", handler, options);
	}

	/**
		`before_deliver`: runs `handler` before Rails hands the built message to
		the delivery method. `message()` reads it, and `Callbacks.abort()`
		cancels the delivery.
	**/
	public static macro function beforeDeliver(handler:Expr, ?options:Expr):Expr {
		return deliverCallback("before_deliver", "beforeDeliver", handler, options);
	}

	/** `after_deliver`: runs `handler` after the delivery. Rails skips it when a `beforeDeliver` callback aborts. **/
	public static macro function afterDeliver(handler:Expr, ?options:Expr):Expr {
		return deliverCallback("after_deliver", "afterDeliver", handler, options);
	}

	/** `around_deliver`: runs `handler` with the delivery as its block argument. **/
	public static macro function aroundDeliver(handler:Expr, ?options:Expr):Expr {
		return deliverCallback("around_deliver", "aroundDeliver", handler, options);
	}

	/**
		`rescue_from`: runs `handler` for an `exception` of a mail action or of a
		delivery, in place of raising it. Because the error is handled, a
		delivery job does not run again.
	**/
	public static macro function rescueFrom(exception:Expr, ?handler:Expr):Expr {
		#if macro
		var unfinished = EditorRequest.unfinishedCall(handler, "handler:Expr", [exception]) ?? methodAtCursor(handler);
		if (unfinished != null) {
			return unfinished;
		}
		return UserCode.expand(() -> {
			var type = switch (UserCode.typeExpr(exception).expr) {
				case TTypeExpr(TClassDecl(ref)): ref.get();
				case _: Context.error("rescueFrom expects an exception class. Use rescueFromNamed(\"Ruby::Constant\", handler) for a class without a Haxe extern.",
						exception.pos);
			}
			var constant = ControllerDsl.rubyClassConstant(type);
			if (constant == "ActiveJob::DeserializationError") {
				referenceError("rescueFrom(DeserializationError) cannot run a method of the mailer: Rails raises this error before it creates the mailer, and then raises NameError for the method. Send the mail from a job with `discardOn(DeserializationError)`.",
					exception.pos);
			}
			return rescue(constant, Context.getType(type.pack.concat([type.name]).join(".")), "rescueFrom", handler);
		});
		#else
		return macro null;
		#end
	}

	/** `rescueFrom` for a Ruby exception class that has no Haxe extern, such as `"Net::SMTPServerBusy"`. **/
	public static macro function rescueFromNamed(exception:String, handler:Expr):Expr {
		#if macro
		var unfinished = methodAtCursor(handler);
		if (unfinished != null) {
			return unfinished;
		}
		return UserCode.expand(() -> {
			if (!ControllerDsl.isSafeRubyConstantPath(exception)) {
				Context.error("rescueFromNamed exception \"" + exception + "\" is not a Ruby constant path.", Context.currentPos());
			}
			return rescue(exception, null, "rescueFromNamed", handler);
		});
		#else
		return macro null;
		#end
	}

	/**
		Builds the message of a mail action from its view classes:
		`mailViews({to: user.email, subject: "Hi"}, {html: HiHtmlView, text: HiTextView}, {name: user.name})`.

		`views` names the view of each part. A mail with one part has one view.
		`locals` has the locals of both views. Each view gets the ones that it
		declares. A local that no view declares is an error, as is a missing one.
		Leave `locals` out when the views declare none.
	**/
	public static macro function mailViews(options:Expr, ?views:Expr, ?locals:Expr):Expr {
		return MailerMacro.mailViewClasses(options, views, locals);
	}

	/**
		`default`: the headers that each message of the mailer starts with.

		A value is a literal, a `static inline final` constant, or the name of a
		private method without arguments. Rails calls that method for each
		message: `defaults({from: senderAddress})` emits
		`default from: -> { sender_address() }`.
	**/
	public static macro function defaults(headers:ExprOf<rails.action_mailer.MailDefaults>):Expr {
		#if macro
		if (EditorRequest.atCursor(headers)) {
			return macro @:pos(headers.pos) ($headers : rails.action_mailer.MailDefaults);
		}
		return UserCode.expand(() -> {
			var mailer = requireMailer("defaults", headers.pos);
			var fields = switch (unwrap(headers).expr) {
				case EObjectDecl(fields) if (fields.length > 0):
					fields;
				case _:
					Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MAILER_DEFAULT_INVALID)
						+ "defaults expects an object literal with at least one header, for example defaults({from: \"team@example.test\"}).",
						headers.pos);
					[];
			}
			var known = mailDefaultsFields();
			for (field in fields) {
				if (known.indexOf(field.field) == -1) {
					Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MAILER_DEFAULT_INVALID)
						+ "defaults has no header option \""
						+ field.field
						+ "\". Use one of the typed ActionMailer header options of MailDefaults: "
						+ known.join(", ")
						+ ".",
						field.expr.pos);
				}
			}
			// The method that gives the value for each message, for the headers that have one.
			var methods = [for (field in fields) computedDefault(mailer, field)];
			// Typing the literal against MailDefaults gives the ordinary Haxe error
			// for a value of the wrong type, for example an Int `from`. A method
			// stands there as a value of the type that it returns.
			var checked:Expr = {
				expr: EObjectDecl([
					for (index => field in fields)
						methods[index] == null ? field : {field: field.field, quotes: field.quotes, expr: methodResult(methods[index], field.expr.pos)}
				]),
				pos: headers.pos
			};
			UserCode.typeExpr(macro @:pos(headers.pos) ($checked : rails.action_mailer.MailDefaults));
			var carriers = [
				for (index => field in fields) {
					var header = RubyNaming.toMethodName(field.field);
					methods[index] == null ? headerCarrier(header, constantValue(field.expr),
						field) : macro @:pos(field.expr.pos) rails.action_mailer.LifecycleDecl.computed($v{header}, $v{methods[index].name});
				}
			];
			return macro @:pos(headers.pos) rails.action_mailer.LifecycleDecl.defaults([$a{carriers}]);
		});
		#else
		return macro null;
		#end
	}

	#if macro
	/** For an editor with the cursor at the name of a method of this mailer: the names of its methods. **/
	static function methodAtCursor(name:Expr):Null<Expr> {
		return EditorRequest.nameAtCursor(name, Context.toComplexType(Context.getLocalType()));
	}

	/** For an editor with the cursor in the options of a callback: the names of the options, or of the methods. **/
	static function unfinishedOptions(options:Null<Expr>):Null<Expr> {
		if (EditorRequest.atCursor(options)) {
			return macro @:pos(options.pos) ($options : rails.macros.MailerDsl.MailActionOptions);
		}
		switch (options == null ? EBlock([]) : options.expr) {
			case EObjectDecl(fields):
				for (field in fields) {
					switch (field.expr.expr) {
						case EArrayDecl(Lambda.find(_, EditorRequest.atCursor) => action) if (action != null):
							return methodAtCursor(action);
						case _:
					}
				}
			case _:
		}
		return null;
	}

	static function callback(kind:String, dslName:String, handler:Expr, options:Null<Expr>):Expr {
		var unfinished = methodAtCursor(handler) ?? unfinishedOptions(options);
		if (unfinished != null) {
			return unfinished;
		}
		var mailer = requireMailer(dslName, handler.pos);
		var method = callbackMethod(mailer, kind, dslName, handler);
		var only:Array<String> = [];
		var except:Array<String> = [];
		if (options != null) {
			switch (unwrap(options).expr) {
				case EConst(CIdent("null")) | EBlock([]):
					// An omitted optional macro argument arrives as `null`, and Haxe
					// parses `{}` as an empty block: both mean "no options".
				case EObjectDecl(fields):
					for (field in fields) {
						switch (field.field) {
							case "only":
								only = actionList(mailer, field.expr, dslName + " only");
							case "except":
								except = actionList(mailer, field.expr, dslName + " except");
							case other:
								Context.error(dslName + " has no option \"" + other + "\". Use only or except.", field.expr.pos);
						}
					}
				case _:
					Context.error(dslName + " options must be an object literal, for example {only: [welcome]}.", options.pos);
			}
		}
		return macro @:pos(handler.pos) rails.action_mailer.LifecycleDecl.callback($v{kind}, $v{method}, $e{stringArray(only, handler.pos)},
			$e{stringArray(except, handler.pos)});
	}

	/** Rails passes the options of a delivery callback to ActiveSupport, which ignores `only` and `except`. **/
	static function deliverCallback(kind:String, dslName:String, handler:Expr, options:Null<Expr>):Expr {
		if (options != null && !options.expr.match(EConst(CIdent("null")))) {
			referenceError(dslName
				+ " has no options. Rails ignores only and except on a delivery callback and runs it for each message. Test actionName() in the method.",
				options.pos);
		}
		return callback(kind, dslName, handler, null);
	}

	/** `type` is the exception type, or null when only its Ruby name is known. **/
	static function rescue(constant:String, type:Null<Type>, dslName:String, handler:Expr):Expr {
		var mailer = requireMailer(dslName, handler.pos);
		var method = callbackMethod(mailer, "rescue_from", dslName, handler);
		var args = methodArgs(findMember(mailer, method).field);
		if (type != null && args != null && args.length == 1 && !Context.unify(type, args[0].t)) {
			referenceError(dslName + " method " + mailer.name + "." + method + " takes " + TypeTools.toString(args[0].t) + ", but Rails passes "
				+ TypeTools.toString(type) + ".",
				handler.pos);
		}
		return macro @:pos(handler.pos) rails.action_mailer.LifecycleDecl.rescue($v{constant}, $v{method});
	}

	/** The method of this mailer that a header names as its value, or null for any other value. **/
	static function computedDefault(mailer:ClassType, field:ObjectField):Null<ClassField> {
		var name = switch (unwrap(field.expr).expr) {
			case EConst(CIdent(name)): name;
			case _: return null;
		}
		var found = findMember(mailer, name);
		if (found == null || found.isStatic || !found.field.kind.match(FMethod(_))) {
			return null;
		}
		callbackMethod(mailer, "default", "defaults " + field.field, field.expr);
		return found.field;
	}

	/** An expression of the type that `method` returns. Only the type is used. **/
	static function methodResult(method:ClassField, pos:Position):Expr {
		var type = switch (Context.follow(method.type)) {
			case TFun(_, result): TypeTools.toComplexType(result);
			case _: null;
		}
		return type == null ? macro @:pos(pos) null : macro @:pos(pos) (null : $type);
	}

	/** The mailer whose `lifecycle` field is being typed; other classes are a compile error. **/
	static function requireMailer(dslName:String, pos:Position):ClassType {
		var local = Context.getLocalClass();
		var classType = local == null ? null : local.get();
		if (classType == null || !extendsMailerBase(classType)) {
			Context.error("MailerDsl."
				+ dslName
				+ " belongs in `static final lifecycle = { ... }` of a @:railsMailer class that extends rails.action_mailer.Base.", pos);
		}
		return classType;
	}

	static function extendsMailerBase(classType:ClassType):Bool {
		var superClass = classType.superClass;
		while (superClass != null) {
			var superType = superClass.t.get();
			if (superType.pack.join(".") == "rails.action_mailer" && superType.name == "Base") {
				return true;
			}
			superClass = superType.superClass;
		}
		return false;
	}

	/**
		The Haxe name of the callback method that `handler` names.

		Only a bare identifier can name a method of this mailer; `Other.method`
		or a lambda is a compile error, because Rails calls the callback by name
		on the mailer object.
	**/
	static function callbackMethod(mailer:ClassType, kind:String, dslName:String, handler:Expr):String {
		var name = switch (unwrap(handler).expr) {
			case EConst(CIdent(name)): name;
			case _:
				referenceError(dslName
					+ " expects a method of this mailer, such as "
					+ dslName
					+ "(attachTerms). Rails calls the callback by name on the mailer object, so a method of another class or a function value cannot be one.",
					handler.pos);
				return "";
		}
		var found = findMember(mailer, name);
		if (found == null) {
			referenceError(dslName + " names no method \"" + name + "\" of mailer " + mailer.name + ". Declare a private instance method " + name
				+ " on the mailer, or correct the name.",
				handler.pos);
			return name;
		}
		var field = found.field;
		if (found.isStatic) {
			referenceError(dslName
				+ " names the static method "
				+ mailer.name
				+ "."
				+ name
				+ ". Rails calls a callback on the mailer object: make it an instance method.",
				handler.pos);
		} else if (!field.kind.match(FMethod(_))) {
			referenceError(dslName + " names " + mailer.name + "." + name + ", which is not a method.", handler.pos);
		} else if (field.isPublic) {
			referenceError(dslName
				+ " names the public method "
				+ mailer.name
				+ "."
				+ name
				+ ". ActionMailer makes every public instance method a mail action, so the callback would also be one: declare it without `public`.",
				handler.pos);
		} else if (kind == "rescue_from") {
			var args = methodArgs(field);
			if (args != null && args.length > 1) {
				referenceError(dslName + " method " + mailer.name + "." + name + " must take no argument, or one: Rails passes only the exception.",
					handler.pos);
			}
		} else if (kind == "around_action" || kind == "around_deliver") {
			var subject = kind == "around_action" ? "action" : "delivery";
			if (!takesOnlyBlock(field)) {
				referenceError(dslName + " method " + mailer.name + "." + name + " must take the mail " + subject
					+ " as its block: declare it as `@:rubyBlockArg function " + name + "(" + subject + ":Void->Void):Void` and call " + subject
					+ "() where the " + subject + " runs.",
					handler.pos);
			}
		} else {
			var args = methodArgs(field);
			if (args != null && args.length > 0) {
				referenceError(dslName + " method " + mailer.name + "." + name + " must take no arguments, because Rails calls it without any.", handler.pos);
			}
		}
		return name;
	}

	static function actionList(mailer:ClassType, expr:Expr, context:String):Array<String> {
		return switch (unwrap(expr).expr) {
			case EArrayDecl(values):
				[for (value in values) actionReference(mailer, value, context)];
			case _:
				[actionReference(mailer, expr, context)];
		}
	}

	/** A mail action: a public instance method of the mailer, which ActionMailer lists in `action_methods`. **/
	static function actionReference(mailer:ClassType, expr:Expr, context:String):String {
		var name = switch (unwrap(expr).expr) {
			case EConst(CIdent(name)): name;
			case _:
				referenceError(context + " expects mail action references, for example {only: [welcome]}.", expr.pos);
				return "";
		}
		var found = findMember(mailer, name);
		if (found == null || found.isStatic || !found.field.kind.match(FMethod(_))) {
			referenceError(context + " names no mail action \"" + name + "\" of mailer " + mailer.name + ". Declare a public instance method " + name
				+ ", or correct the name.",
				expr.pos);
		} else if (!found.field.isPublic) {
			referenceError(context
				+ " names the private method "
				+ mailer.name
				+ "."
				+ name
				+ ", which is not a mail action. Rails would never match it.",
				expr.pos);
		}
		return name;
	}

	static function referenceError(message:String, pos:Position):Void {
		Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MAILER_LIFECYCLE_REFERENCE) + message, pos);
	}

	/** The member `name` of the mailer or a superclass; instance fields first. **/
	static function findMember(classType:ClassType, name:String):Null<{field:ClassField, isStatic:Bool}> {
		var current:Null<ClassType> = classType;
		while (current != null) {
			for (field in current.fields.get()) {
				if (field.name == name) {
					return {field: field, isStatic: false};
				}
			}
			for (field in current.statics.get()) {
				if (field.name == name) {
					return {field: field, isStatic: true};
				}
			}
			current = current.superClass == null ? null : current.superClass.t.get();
		}
		return null;
	}

	static function methodArgs(field:ClassField):Null<Array<{name:String, opt:Bool, t:Type}>> {
		return switch (TypeTools.follow(field.type)) {
			case TFun(args, _): args;
			case _: null;
		}
	}

	/** True when the only argument of `field` is a Ruby block without arguments, as an around callback needs. `ControllerDsl` uses it too. **/
	public static function takesOnlyBlock(field:ClassField):Bool {
		var args = methodArgs(field);
		return field.meta.has(":rubyBlockArg") && args != null && args.length == 1 && isVoidCallback(args[0].t);
	}

	static function isVoidCallback(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TFun(args, ret): args.length == 0 && TypeTools.toString(TypeTools.follow(ret)) == "Void";
			case _: false;
		}
	}

	/** The field names of `MailDefaults`, in declaration order. **/
	static function mailDefaultsFields():Array<String> {
		var out:Array<String> = [];
		switch (TypeTools.follow(Context.getType("rails.action_mailer.MailDefaults"))) {
			case TAnonymous(anon):
				var fields = anon.get().fields.copy();
				fields.sort((left, right) -> Context.getPosInfos(left.pos).min - Context.getPosInfos(right.pos).min);
				for (field in fields) {
					out.push(field.name);
				}
			case _:
		}
		return out;
	}

	/**
		The compile-time value of one header, which `defaults` has already
		typed against `MailDefaults`: a `String`, or an `Array<String>` when
		`list` is true. Null when the value is not a constant, such as a local
		variable, a call, or `MailAddress.unchecked(...)`.

		The value is typed again on its own, without the `MailAddress`
		conversion, whose inline body would hide the literal. A literal stays a
		constant, and Haxe inlines a `static inline final` constant.
	**/
	static function constantValue(expr:Expr):Null<{values:Array<String>, list:Bool}> {
		return switch (unwrapTyped(UserCode.typeExpr(expr)).expr) {
			case TConst(TString(value)):
				{values: [value], list: false};
			case TArrayDecl(items):
				var values:Array<String> = [];
				for (item in items) {
					switch (unwrapTyped(item).expr) {
						case TConst(TString(value)):
							values.push(value);
						case _:
							return null;
					}
				}
				{values: values, list: true};
			case _:
				null;
		}
	}

	static function headerCarrier(header:String, value:Null<{values:Array<String>, list:Bool}>, field:ObjectField):Expr {
		var pos = field.expr.pos;
		if (value == null) {
			Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MAILER_DEFAULT_INVALID)
				+ "defaults header \""
				+ field.field
				+
				"\" must be a String or Array<String> literal, or a static inline final constant. Ruby sets the default once, when it loads the mailer. For a value that changes per message, name a private method of the mailer that returns it.",
				pos);
			return macro null;
		}
		for (item in value.values) {
			if (item.length == 0) {
				Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MAILER_DEFAULT_INVALID)
					+ "defaults header \""
					+ field.field
					+ "\" has an empty value. Remove the header, or give it a value.",
					pos);
			}
		}
		return macro @:pos(pos) rails.action_mailer.LifecycleDecl.header($v{header}, $e{stringArray(value.values, pos)}, $v{value.list});
	}

	static function stringArray(values:Array<String>, pos:Position):Expr {
		return {
			expr: EArrayDecl([for (value in values) macro $v{value}]),
			pos: pos
		};
	}

	static function unwrap(expr:Expr):Expr {
		return switch (expr.expr) {
			case EParenthesis(inner) | ECheckType(inner, _) | EMeta(_, inner): unwrap(inner);
			case _: expr;
		}
	}

	static function unwrapTyped(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): unwrapTyped(inner);
			case TBlock([inner]): unwrapTyped(inner);
			case _: expr;
		}
	}
	#end
}

/** The names that an editor offers for the options of a callback. The macro checks the values. **/
typedef MailActionOptions = {
	?only:Array<Void->Void>,
	?except:Array<Void->Void>
}
