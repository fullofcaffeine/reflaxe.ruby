package catalog;

import haxe.macro.Context;
import haxe.macro.Expr.Field;

class ReadsOwnerMacro {
	public static macro function build():Array<Field> {
		switch (Context.getType("accounts.Owner")) {
			case TInst(owner, _):
				owner.get().fields.get();
			case _:
		}
		return Context.getBuildFields();
	}
}
