package reflaxe.ruby.rails;

import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyAST.RubyBlock;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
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

	/** `PermitSpec.object(name)`: `{prefs: {}}`. **/
	public static function anyObject(name:TypedExpr):RubyExpr {
		return RubySymbolHash([{key: columnName(name), value: RubySymbolHash([])}]);
	}

	static function columnName(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(name)): RubyNaming.toMethodName(name);
			case _: "";
		}
	}
}
