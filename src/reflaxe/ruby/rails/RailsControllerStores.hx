package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fieldAccessRawName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyNaming;

/** The parts of `RubyCompiler` that a store call needs. **/
typedef RailsControllerStoreRenderers = {
	final compileExpr:TypedExpr->RubyExpr;
	final printReceiver:RubyExpr->String;
	final printInlineExpr:TypedExpr->String;
}

/**
	Lowers `flash`, `session()` and `cookies()` of a controller, and the readers
	of them in a request test, to the `[]`, `[]=` and `delete` of Rails.

	A controller store is a `KeyValueStore`, a `FlashStore` or a `SessionStore`.
	`rails.test.RequestFlash`, `RequestSession` and `RequestCookies` only read, so
	`notice()` without a value is `flash[:notice]`.
**/
class RailsControllerStores {
	public static function compile(callee:TypedExpr, params:Array<TypedExpr>, renderers:RailsControllerStoreRenderers):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(target, access):
				var name = fieldAccessRawName(access);
				switch (storeOf(target)) {
					case Flash if (params.length == 1 && (name == "notice" || name == "alert")):
						assign(flash(target, renderers), RubySymbol(name), params[0], renderers);
					case Flash if (params.length == 1 && (name == "noticeNow" || name == "alertNow")):
						var now = RubyMember(flash(target, renderers), "now");
						assign(now, RubySymbol(name.substr(0, name.length - "Now".length)), params[0], renderers);
					case TestReader if (params.length == 0 && (name == "notice" || name == "alert")):
						RubyIndex(renderers.compileExpr(target), RubySymbol(name));
					case TestReader if (params.length == 1 && name == "get"):
						RubyIndex(renderers.compileExpr(target), key(params[0], renderers.compileExpr));
					case store = Flash | Plain:
						var receiver = store == Flash ? flash(target, renderers) : renderers.compileExpr(target);
						switch (name) {
							case "get" if (params.length == 1): RubyIndex(receiver, key(params[0], renderers.compileExpr));
							case "set" if (params.length == 2): assign(receiver, key(params[0], renderers.compileExpr), params[1], renderers);
							case "delete" if (params.length == 1): RubyCall(receiver, "delete", [key(params[0], renderers.compileExpr)]);
							case _: null;
						}
					case _: null;
				}
			case _: null;
		}
	}

	/** The Rails key: the name of a typed key, a String literal in snake_case, or any other value as it is. **/
	public static function key(expr:TypedExpr, compileExpr:TypedExpr->RubyExpr):RubyExpr {
		var name = RailsSessionKeys.railsName(expr);
		return switch (expr.expr) {
			case _ if (name != null): RubySymbol(name);
			case TConst(TString(value)): RubySymbol(RubyNaming.toLocalName(value));
			case _: compileExpr(expr);
		}
	}

	static function assign(target:RubyExpr, key:RubyExpr, value:TypedExpr, renderers:RailsControllerStoreRenderers):RubyExpr {
		return RubyRawExpr(renderers.printReceiver(RubyIndex(target, key)) + " = " + renderers.printInlineExpr(value));
	}

	/** The `flash` of a controller is a Haxe property, and its getter has no Ruby method. **/
	static function flash(expr:TypedExpr, renderers:RailsControllerStoreRenderers):RubyExpr {
		var access = switch (unwrapTypedExpr(expr).expr) {
			case TCall(getter, []): unwrapTypedExpr(getter).expr;
			case other: other;
		}
		return switch (access) {
			case TField(controller, field) if (["get_flash", "flash"].contains(fieldAccessRawName(field))):
				RubyCall(renderers.compileExpr(controller), "flash", []);
			case _: renderers.compileExpr(expr);
		}
	}

	static function storeOf(expr:TypedExpr):ControllerStore {
		return switch (expr.t) {
			case TInst(classRef, _):
				var type = RubyTypeSnapshots.classOf(classRef);
				switch [type.pack, type.name] {
					case [["rails", "action_controller"], "FlashStore"]: Flash;
					case [["rails", "action_controller"], "KeyValueStore" | "SessionStore"]: Plain;
					case [["rails", "test"], "RequestFlash" | "RequestSession" | "RequestCookies"]: TestReader;
					case _: None;
				}
			case _: None;
		}
	}
}

private enum abstract ControllerStore(Int) {
	var None;
	var Flash;
	var Plain;
	var TestReader;
}
#end
