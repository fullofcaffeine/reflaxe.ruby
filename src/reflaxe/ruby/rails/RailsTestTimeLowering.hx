package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.TypedExpr;
import reflaxe.ruby.ast.RubyAST.RubyBlock;
import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;

/**
	Lowers `rails.test.TimeTravel` to the time helpers of Rails: `travel_to`,
	`travel`, `travel_back` and `freeze_time`, with or without a block.

	The names and the result are the same in Minitest and in RSpec. An inline
	function becomes the block, and a function value is passed as `&body`.
**/
class RailsTestTimeLowering {
	public static function compile(name:String, params:Array<TypedExpr>, compileExpr:TypedExpr->RubyExpr, compileBlock:TypedExpr->RubyBlock):Null<RubyExpr> {
		return switch (name) {
			case "travelTo" if (params.length >= 1):
				call("travel_to", [RubyPositionalArgument(compileExpr(params[0]))], params[1], compileExpr, compileBlock);
			case "travel" if (params.length >= 1):
				call("travel", [RubyPositionalArgument(compileExpr(params[0]))], params[1], compileExpr, compileBlock);
			case "travelBack": call("travel_back", [], params[0], compileExpr, compileBlock);
			case "freezeTime": call("freeze_time", [], params[0], compileExpr, compileBlock);
			case _: null;
		}
	}

	static function call(name:String, args:Array<RubyCallArgument>, body:Null<TypedExpr>, compileExpr:TypedExpr->RubyExpr,
			compileBlock:TypedExpr->RubyBlock):RubyExpr {
		var written = body == null ? null : unwrapTypedExpr(body);
		return switch (written?.expr) {
			case null | TConst(TNull): RubyCallableCall(null, name, args);
			case TFunction(_): RubyCallableCall(null, name, args, compileBlock(written));
			case _: RubyCallableCall(null, name, args.concat([RubyBlockPassArgument(compileExpr(written))]));
		}
	}
}
#end
