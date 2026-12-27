package rails.action_controller;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
	The declared name of a cookie.

	Declare it once. The controller writes it, and a request test reads it, with
	the same name:

	```haxe
	class TodoCookies {
		public static inline final filter = CookieKey.of("todo_filter");
	}

	cookies().set(TodoCookies.filter, "open"); // cookies[:todo_filter] = "open"
	equal("open", cookies().get(TodoCookies.filter)); // in a test
	```

	The value of a cookie is a `String`. The name is the one of the Ruby code:
	lowercase letters, digits and underscores. A key is its name as a Ruby
	`String`, and Rails reads a String and a Symbol in the same way.
**/
abstract CookieKey(String) to String {
	public static macro function of(name:ExprOf<String>):ExprOf<CookieKey> {
		switch (name.expr) {
			case EConst(CString(text, _)) if (~/^[a-z_][a-z0-9_]*$/.match(text)):
			case _:
				Context.error("CookieKey.of needs the name of the cookie as a text of lowercase letters, digits and underscores, for example CookieKey.of(\"todo_filter\").",
					name.pos);
		}
		return macro @:pos(name.pos) (@:privateAccess rails.action_controller.CookieKey.fromCheckedName($name) : rails.action_controller.CookieKey);
	}

	/** Only for `of`. The cast is the identity conversion of the abstract, as in `SessionKey`. **/
	static inline function fromCheckedName(name:String):CookieKey {
		return cast name;
	}
}
