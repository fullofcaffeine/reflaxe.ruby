package rails.cache;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;
#end

/**
	The name of a cache entry and the type of its value.

	```haxe
	class BoardCache {
		public static inline final openCount:CacheKey<Int> = CacheKey.named("board/open_count");
	}

	Rails.cache.fetch(BoardCache.openCount.at(user), {expiresIn: 10.minutes()}, () -> Todo.openFor(user.id).count());
	```

	**The value types.** Rails writes a value with `Marshal`. `named` accepts the
	types that come back equal: `String`, numbers, `Bool`, arrays, maps with
	`String` or `Int` keys, structures, enums, and `Null` of these inside another
	value. It refuses a model, which would come back with the columns of the day
	it was stored, a class instance, a function, and `Dynamic`.

	**Another deploy.** An entry outlives the code that wrote it. The name of a
	structure or an enum gets a short digest of its fields, `"board/rows:1f3a9c07"`,
	so new code with other fields does not read an old entry.
**/
abstract CacheKey<T>(KeyPart) {
	/** The key of the type that the variable declares, as in `final count:CacheKey<Int> = CacheKey.named("count")`. **/
	public static macro function named(name:ExprOf<String>):Expr {
		return checked(name);
	}

	/** One entry for each `part`, such as a record: `key.at(user)` is `["board/open_count", user]`. **/
	public inline function at(part:KeyPart):CacheKey<T> {
		return cast([(cast this : KeyPart), part] : Array<KeyPart>);
	}

	#if macro
	static function checked(name:Expr):Expr {
		var text = switch (name.expr) {
			case EConst(CString(text, _)) if (~/^[a-z][a-z0-9_\/]*$/.match(text)): text;
			case _: UserCode.fail("CacheKey.named needs a literal name of lowercase letters, digits, `_` and `/`, for example \"board/open_count\".", name.pos);
		}
		var expected = Context.getExpectedType();
		var value = switch (expected == null ? null : Context.follow(expected)) {
			case TAbstract(_.toString() => "rails.cache.CacheKey", [value]) if (!Context.follow(value).match(TMono(_))): value;
			case _:
				if (EditorRequest.active()) {
					return macro @:pos(name.pos) (cast $v{text} : rails.cache.CacheKey<Dynamic>);
				}
				UserCode.fail("Declare the type of the value: `final count:CacheKey<Int> = CacheKey.named(\"" + text + "\")`.", name.pos);
		}
		var problem = CacheValues.problem(value);
		if (problem != null && !EditorRequest.active()) {
			UserCode.fail(rails.macros.RailsDiagnosticCodes.tag(rails.macros.RailsDiagnosticCodes.CACHE_VALUE_TYPE) + problem, name.pos);
		}
		var digest = CacheValues.digest(value);
		return macro @:pos(name.pos) (cast $v{digest == null ? text : text + ":" + digest});
	}
	#end
}
