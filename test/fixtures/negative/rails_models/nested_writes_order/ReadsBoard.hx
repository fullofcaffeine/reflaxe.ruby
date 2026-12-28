import haxe.macro.Context;
import haxe.macro.Expr.Field;

class ReadsBoard {
	public static macro function build():Array<Field> {
		switch (Context.getType("Main.Board")) {
			case TInst(board, _):
				board.get().fields.get();
			case _:
		}
		return Context.getBuildFields();
	}
}
