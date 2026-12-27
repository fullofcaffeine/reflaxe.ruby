package reflaxe.ruby.rails;

import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyAST.RubyBlock;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyASTPrinter;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.naming.RubyNaming;

/**
	Ruby for a permit list with a JSON column.

	Rails `permit(prefs: {})` keeps an object, but it drops an array of objects
	and an array in an array. A JSON column can hold each of them. So the column
	is read by its name, and `permit` checks every other key:

		params.require("todo").then { |attributes|
		  attributes.except(:prefs).permit([:title]).merge(attributes.slice(:prefs).to_unsafe_h)
		}

	`except` is there for apps where an unpermitted key raises an error.
**/
class RailsStrongParams {
	static inline final BLOCK_ARGUMENT = "attributes";

	/** `ParamsRuntime.permitWithColumns(params, filters, columns)`. **/
	public static function permitWithColumns(params:RubyExpr, filters:RubyExpr, columns:TypedExpr):RubyExpr {
		var names = switch (unwrapTypedExpr(columns).expr) {
			case TArrayDecl(values): [for (value in values) RubySymbol(columnName(value))];
			case _: [];
		}
		var attributes = RubyLocal(BLOCK_ARGUMENT);
		var checked = RubyCall(RubyCall(attributes, "except", names), "permit", [filters]);
		var whole = RubyCall(RubyCall(attributes, "slice", names), "to_unsafe_h", []);
		var block:RubyBlock = {args: [BLOCK_ARGUMENT], body: [RubyExprStatement(RubyCall(checked, "merge", [whole]))]};
		return RubyCallableCall(params, "then", [], block);
	}

	/** `PermitSpec.object(name, ?exact)`: `{prefs: {}}`. **/
	public static function anyObject(params:Array<TypedExpr>):RubyExpr {
		return switch (unwrapTypedExpr(params[0]).expr) {
			case TConst(TString(value)) if (isExact(params[1])): RubySymbolHash([{key: value, value: RubySymbolHash([])}]);
			case _: RubySymbolHash([{key: columnName(params[0]), value: RubySymbolHash([])}]);
		}
	}

	/** `PermitSpec.field(name, ?exact)`: `:title`. **/
	public static function field(params:Array<TypedExpr>, compileExpr:TypedExpr->RubyExpr):RubyExpr {
		return switch (unwrapTypedExpr(params[0]).expr) {
			case TConst(TString(value)): RubySymbol(isExact(params[1]) ? value : keyName(value));
			case _: RubyCall(compileExpr(params[0]), "to_sym", []);
		}
	}

	/** `PermitSpec.nested(name, children, ?exact)`: `{cards_attributes: [:title]}`. **/
	public static function nested(params:Array<TypedExpr>, compileExpr:TypedExpr->RubyExpr):RubyExpr {
		var children = compileExpr(params[1]);
		return switch (unwrapTypedExpr(params[0]).expr) {
			case TConst(TString(value)):
				RubySymbolHash([{key: isExact(params[2]) ? value : keyName(value), value: children}]);
			case _:
				// RubyAST hash nodes require static keys. Hash.[] or staged []= would add
				// observable, monkey-patchable dispatch unlike a literal, so keep this
				// non-canonical expression-key path as one inventoried raw/print fallback.
				var key = RubyCall(compileExpr(params[0]), "to_sym", []);
				RubyRawExpr("{" + RubyASTPrinter.printEmbeddedExpr(key) + " => " + RubyASTPrinter.printEmbeddedExpr(children) + "}");
		}
	}

	/** The Ruby name of a request key. `_destroy` of nested attributes keeps its underscore: Rails reads that name. **/
	public static function keyName(name:String):String {
		return name == "_destroy" ? name : RubyNaming.toMethodName(name);
	}

	/** True for a key inside a JSON value. It is the Haxe name of the field, because the value keeps its keys. **/
	static function isExact(argument:Null<TypedExpr>):Bool {
		return argument != null && unwrapTypedExpr(argument).expr.match(TConst(TBool(true)));
	}

	static function columnName(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(name)): RubyNaming.toMethodName(name);
			case _: "";
		}
	}
}
