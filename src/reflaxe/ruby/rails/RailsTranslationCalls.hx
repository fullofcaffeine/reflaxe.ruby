package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyAST;
import reflaxe.ruby.compiler.RubyMetadataLiterals.metaStringParam;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;
import reflaxe.ruby.compiler.RubyPrivateFields;
import reflaxe.ruby.compiler.RubyTypeSnapshots;

/**
	Lowers the texts of a locale file to the Rails calls `t` and `l`.

	`hxruby:translations` writes one extern class for each level of the locale
	file. `@:railsText("todos.index.title")` on a method is the key of a text,
	`@:railsTextGroup("todos.index")` on a variable is the key of a level, and
	`@:railsTextFormat("short")` is the name of a date format. No object exists
	for a level, so `Texts.todos.index.title()` never compiles its
	receiver: the whole path becomes `t("todos.index.title")`.

	Where `self` has the Rails helper, the call is `t(...)`: in a view, and in an
	instance method of a controller or a mailer. Other code calls `I18n.t(...)`.
	`I18n.t` does not escape the values of an `_html` text, so other code gets
	such a text from `ActionController::Base.helpers.t(...)`.

	Haxe itself reports a wrong key and a missing or an unknown value, because
	both are fields. This class reports the uses that Haxe accepts and that have
	no Ruby: a text without its call, a level as a value, values that are no
	object literal, and markup in an attribute.
**/
class RailsTranslationCalls {
	static inline final TEXT = ":railsText";
	static inline final GROUP = ":railsTextGroup";
	static inline final FORMAT = ":railsTextFormat";
	static inline final API = "rails.I18n";

	/** The Haxe bases of the classes whose instances have `t` and `l`. **/
	static final HELPER_OWNERS = ["rails.action_controller.Base", "rails.action_mailer.Base"];

	/**
		The Ruby of a text or of a function of `rails.I18n` that is no plain
		method call, or null for every other call. `compile` lowers an argument,
		and `inView` is true when the code runs in a template.
	**/
	public static function call(callee:TypedExpr, params:Array<TypedExpr>, compile:TypedExpr->RubyExpr, inView:Bool):Null<RubyExpr> {
		var key = switch (unwrap(callee).expr) {
			case TField(_, FStatic(owner, field)):
				if (isApi(owner)) {
					return apiCall(field.toString(), params, compile, inView);
				}
				isTextClass(owner) ? metaStringParam(field.get().meta, TEXT, 0) : null;
			case TField(_, FInstance(owner, _, field)):
				isTextClass(owner) ? metaStringParam(field.get().meta, TEXT, 0) : null;
			case _: null;
		}
		if (key == null) {
			return null;
		}
		var args = [RubyPositionalArgument(RubyString(key))];
		if (params.length == 1) {
			// The type of the parameter has the Ruby names; the type of the literal does not.
			var names = switch (Context.follow(callee.t)) {
				case TFun(wanted, _): wanted[0].t;
				case _: params[0].t;
			}
			args = args.concat(values(params[0], names, compile));
		}
		var receiver = hasHelper("t",
			inView) ? null : isHtmlKey(key) ? RubyMember(RubyConstantPath("ActionController::Base"), "helpers") : RubyConstantPath("I18n");
		return RubyCallableCall(receiver, "t", args);
	}

	/** Reports a text without its call, or a level of the locale file, that ordinary code or a view uses as a value. `expr` must be a `TField`. **/
	public static function rejectValue(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TField(_, FStatic(owner, field) | FInstance(owner, _, field) | FClosure({c: owner}, field)) if (isTextClass(owner)):
				var text = metaStringParam(field.get().meta, TEXT, 0);
				Context.error(RailsDiagnosticText.textNotCalled(text ?? metaStringParam(field.get().meta, GROUP, 0) ?? field.toString(), text != null),
					expr.pos);
				true;
			case _: false;
		}
	}

	/** True when `expr` itself is a text or a call of `rails.I18n`, so its output depends on the locale. **/
	public static function readsLocale(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TField(_, FStatic(owner, _)): isTextClass(owner) || isApi(owner);
			case _: false;
		}
	}

	/** Reports `value`, the value of the attribute `name`, when it is markup. **/
	public static function checkAttribute(name:String, value:TypedExpr):Void {
		switch (unwrap(value).t) {
			case TAbstract(_.toString() => "rails.action_view.SafeHtml", _):
				Context.error(RailsDiagnosticText.htmlInAttribute(name), value.pos);
			case _:
		}
	}

	/** The rule of Rails (`ActiveSupport::HtmlSafeTranslation.html_safe_translation_key?`). **/
	static function isHtmlKey(key:String):Bool {
		return ~/(_|\b)html$/.match(key);
	}

	/** True for a class that `hxruby:translations` wrote. This runs for each call of a method, so it reads the snapshot. **/
	static function isTextClass(owner:Ref<ClassType>):Bool {
		var found = RubyTypeSnapshots.classOf(owner);
		return found.isExtern && found.meta.has(":railsTexts");
	}

	/** `@:native("I18n")` replaces the path, and an app can have an extern of its own for that constant. **/
	static function isApi(owner:Ref<ClassType>):Bool {
		return owner.toString() == "I18n" && RubyTypeSnapshots.classOf(owner).module == API;
	}

	static function apiCall(name:String, params:Array<TypedExpr>, compile:TypedExpr->RubyExpr, inView:Bool):Null<RubyExpr> {
		return switch [name, params.length] {
			case ["l", 1 | 2]:
				var args = [RubyPositionalArgument(compile(params[0]))];
				if (params.length == 2 && !unwrap(params[1]).expr.match(TConst(TNull))) {
					var format = levelMeta(params[1], FORMAT);
					args.push(RubyKeywordArgument("format", format == null ? compile(params[1]) : RubySymbol(format)));
				}
				RubyCallableCall(hasHelper("l", inView) ? null : RubyConstantPath("I18n"), "l", args);
			case ["lookup", 3]:
				var group = levelMeta(params[0], GROUP);
				if (group == null) {
					Context.error(RailsDiagnosticText.textGroupNotNamed(), params[0].pos);
				}
				RubyCallableCall(RubyConstantPath("I18n"), "t", [
					RubyPositionalArgument(compile(params[1])),
					RubyKeywordArgument("scope", RubyString(group)),
					RubyKeywordArgument("default", compile(params[2]))
				]);
			case ["availableLocale", 1]:
				RubyIndex(RubyCallableCall(RubyMember(RubyConstantPath("I18n"), "available_locales"), "index_by", [RubyBlockPassArgument(RubySymbol("to_s"))]),
					compile(params[0]));
			case _: null;
		}
	}

	/** What the generator wrote on the field that `expr` reads, or null. **/
	static function levelMeta(expr:TypedExpr, name:String):Null<String> {
		return switch (unwrap(expr).expr) {
			case TField(_, FStatic(_, field) | FInstance(_, _, field)): metaStringParam(field.get().meta, name, 0);
			case _: null;
		}
	}

	/** The keyword arguments of the `{...}` that a text gets. The generated type gives the Ruby name of each value. **/
	static function values(value:TypedExpr, names:Type, compile:TypedExpr->RubyExpr):Array<RubyCallArgument> {
		return switch (unwrap(value).expr) {
			case TObjectDecl(fields):
				[
					for (field in fields)
						RubyKeywordArgument(rubyName(names, field.name), compile(field.expr))
				];
			case _:
				Context.error(RailsDiagnosticText.textValuesNotLiteral(), value.pos);
				[];
		}
	}

	static function rubyName(values:Type, name:String):String {
		switch (Context.follow(values)) {
			case TAnonymous(_.get() => type):
				for (field in type.fields) {
					if (field.name == name) {
						return metaStringParam(field.meta, ":native", 0) ?? name;
					}
				}
			case _:
		}
		return name;
	}

	/** True when `self` has the Rails method `name` and the class has no method of its own with that name. **/
	static function hasHelper(name:String, inView:Bool):Bool {
		if (inView) {
			return true;
		}
		var current = RubyPrivateFields.currentInstance();
		while (current != null) {
			if (HELPER_OWNERS.contains(current.pack.concat([current.name]).join("."))) {
				return true;
			}
			for (field in current.fields.get()) {
				if (field.name == name) {
					return false;
				}
			}
			current = current.superClass == null ? null : RubyTypeSnapshots.classOf(current.superClass.t);
		}
		return false;
	}
}
#end
