package rails.action_controller;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
	The declared name of a Rails flash message other than `notice` and `alert`.

	Declare it once. The controller writes it, and a request test reads it, with
	the same name:

	```haxe
	class TodoFlash {
		public static inline final warning = FlashKey.of("warning");
	}

	flash.set(TodoFlash.warning, "The list is full."); // flash[:warning] = "The list is full."
	equal("The list is full.", flash.get(TodoFlash.warning)); // in a test
	```

	The value of a flash message is a `String`. The name is the one of the Ruby
	code: lowercase letters, digits and underscores. A key is its name as a Ruby
	`String`, and Rails reads a String and a Symbol in the same way.
**/
abstract FlashKey(String) to String {
	public static macro function of(name:ExprOf<String>):ExprOf<FlashKey> {
		switch (name.expr) {
			case EConst(CString(text, _)) if (~/^[a-z_][a-z0-9_]*$/.match(text)):
			case _:
				Context.error("FlashKey.of needs the name of the message as a text of lowercase letters, digits and underscores, for example FlashKey.of(\"warning\").",
					name.pos);
		}
		return macro @:pos(name.pos) (@:privateAccess rails.action_controller.FlashKey.fromCheckedName($name) : rails.action_controller.FlashKey);
	}

	/** Only for `of`. The cast is the identity conversion of the abstract, as in `SessionKey`. **/
	static inline function fromCheckedName(name:String):FlashKey {
		return cast name;
	}
}
