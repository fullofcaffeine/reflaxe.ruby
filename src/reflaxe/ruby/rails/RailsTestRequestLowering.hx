package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyStringLiteral;
import reflaxe.ruby.ast.RubySymbolLiteral.rubySymbolLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.typedStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

/** The expression printers of `RubyCompiler` that a request call needs. **/
typedef RailsTestRequestRenderers = {
	final printInlineExpr:TypedExpr->String;

	/** The path of a request, without the compile-time carrier around it. **/
	final printPath:TypedExpr->String;

	/** `params: ..., headers: ...` for an object literal. **/
	final keywordArgs:TypedExpr->Array<String>;

	/** `title: "Ship", is_completed: false` for an object literal, else null. **/
	final attributes:TypedExpr->Null<String>;
}

/**
	Lowers `rails.test.Request` and `rails.test.RequestParams` to the
	integration test methods of Rails.

	`as` names a request encoder. Rails looks it up with a Symbol. A String finds
	no encoder, and Rails then sends the params as a form without an error. So the
	value is always written as a Symbol.
**/
class RailsTestRequestLowering {
	public static function compile(owner:String, name:String, params:Array<TypedExpr>, renderers:RailsTestRequestRenderers):Null<RubyExpr> {
		if (owner == "rails.test.RequestParams") {
			return name == "modelRoot" && params.length == 2 ? modelParams(params, renderers) : null;
		}
		return switch (name) {
			case "get" | "post" | "patch" | "put" | "delete" | "head" if (params.length == 1 || params.length == 2):
				var args = [renderers.printPath(params[0])];
				RubyRawExpr(name + "(" + args.concat(params.length == 2 ? options(params[1], renderers) : []).join(", ") + ")");
			case "followRedirect" if (params.length == 0):
				RubyRawExpr("follow_redirect!");
			case "responseBody" if (params.length == 0):
				RubyRawExpr("response.body");
			case "responseMediaType" if (params.length == 0):
				RubyRawExpr("response.media_type");
			case _:
				null;
		}
	}

	static function options(expr:TypedExpr, renderers:RailsTestRequestRenderers):Array<String> {
		return switch (unwrapTypedExpr(expr)) {
			case {expr: TObjectDecl(fields), pos: pos, t: type}:
				var others = [for (field in fields) if (field.name != "as") field];
				var args = renderers.keywordArgs({expr: TObjectDecl(others), pos: pos, t: type});
				for (field in fields) {
					if (field.name == "as") {
						var literal = typedStringLiteral(field.expr);
						args.push("as: " + (literal == null ? "(" + renderers.printInlineExpr(field.expr) + ").to_sym" : rubySymbolLiteral(literal)));
					}
				}
				args;
			case other:
				// Ruby takes these as keywords. One positional object raises ArgumentError in Rails.
				Context.error("The options of a test request must be an object literal, for example {params: params(Todo, {title: \"Ship\"})}.", other.pos);
				[];
		}
	}

	static function modelParams(params:Array<TypedExpr>, renderers:RailsTestRequestRenderers):RubyExpr {
		var root = typedStringLiteral(params[0]);
		var attributes = renderers.attributes(params[1]);
		if (root == null || attributes == null) {
			Context.error("RequestParams.model must lower to a literal root and object-literal attrs.", params[0].pos);
			return RubyNil;
		}
		return RubyRawExpr("{" + RubyStringLiteral.quote(root) + " => {" + attributes + "}}");
	}
}
#end
