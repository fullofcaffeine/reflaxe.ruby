package rails.action_controller;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
	A typed key of the Rails session: its Rails name and the type of its value.

	Declare each key once, with the factory for its value type, and pass it to
	the controller session store:

	```haxe
	class TodoSession {
		public static inline final lastViewedTodoId = SessionKey.int("last_viewed_todo_id");
	}

	session().set(TodoSession.lastViewedTodoId, todo.id); // session[:last_viewed_todo_id] = todo.id
	var id:Null<Int> = session().get(TodoSession.lastViewedTodoId);
	session().delete(TodoSession.lastViewedTodoId);
	```

	**Why the value types are closed.** Rails keeps the session between
	requests in a serialized form. The default store, `CookieStore`, uses the
	cookie serializer, which is JSON since `config.load_defaults 7.0`
	(`ActiveSupport::JSON`). A value that JSON cannot carry changes on the next
	request: a Haxe object or class instance comes back as a `Hash` with
	`String` keys, or as its `to_s` text, and a `Symbol` comes back as a
	`String`. In the request that stores it the value still looks right, so the
	mistake shows only on the next request. The factories below are the only
	way to make a key, and each one allows a value type that JSON keeps:
	`String`, `Int`, `Float`, `Bool`, and an array of one of them. A Ruby
	`Integer` stays an `Integer` and a `Float` stays a `Float`. The one loss is
	a non-finite `Float`: ActiveSupport writes `NaN` and the infinities as
	`null`, so they come back as `null`. The other session stores (cache,
	ActiveRecord, MessagePack cookies) keep these values too.

	**The Rails name.** The argument is the key as Ruby code writes it:
	`SessionKey.int("user_id")` is `session[:user_id]`, and Rails-owned code
	reads it with the same name. The macro accepts only a string literal of
	lowercase letters, digits, and underscores. Upper-case letters are rejected
	because the deprecated `String` keys turned `"lastTodoTitle"` into
	`:last_todo_title`: a typed key spelled the old way would name a different
	session entry. The keys that Rails writes itself (`session_id`,
	`_csrf_token`, `flash`) are rejected too.

	**Erasure.** A key is its Rails name as a Ruby `String`. With
	`static inline final`, Haxe copies the key into each use, so no Ruby code
	holds it, and the compiler emits `session[:name]`. A `static final` key
	works the same way in session calls; its class also keeps the name as a
	class-level `String`. A key that reaches a session call through a variable
	or a parameter is passed as that `String`, which Rails reads the same way,
	because session keys are strings.
**/
abstract SessionKey<T>(String) {
	/** A key whose value is a `String`. **/
	public static macro function string(name:ExprOf<String>):ExprOf<SessionKey<String>> {
		return checkedKey(name, macro :String);
	}

	/** A key whose value is an `Int`. JSON keeps a Ruby `Integer` an `Integer`. **/
	public static macro function int(name:ExprOf<String>):ExprOf<SessionKey<Int>> {
		return checkedKey(name, macro :Int);
	}

	/** A key whose value is a `Float`. `NaN` and the infinities come back as `null`. **/
	public static macro function float(name:ExprOf<String>):ExprOf<SessionKey<Float>> {
		return checkedKey(name, macro :Float);
	}

	/** A key whose value is a `Bool`. **/
	public static macro function bool(name:ExprOf<String>):ExprOf<SessionKey<Bool>> {
		return checkedKey(name, macro :Bool);
	}

	/** A key whose value is an `Array<String>`. **/
	public static macro function stringArray(name:ExprOf<String>):ExprOf<SessionKey<Array<String>>> {
		return checkedKey(name, macro :Array<String>);
	}

	/** A key whose value is an `Array<Int>`. **/
	public static macro function intArray(name:ExprOf<String>):ExprOf<SessionKey<Array<Int>>> {
		return checkedKey(name, macro :Array<Int>);
	}

	/** A key whose value is an `Array<Float>`. **/
	public static macro function floatArray(name:ExprOf<String>):ExprOf<SessionKey<Array<Float>>> {
		return checkedKey(name, macro :Array<Float>);
	}

	/** A key whose value is an `Array<Bool>`. **/
	public static macro function boolArray(name:ExprOf<String>):ExprOf<SessionKey<Array<Bool>>> {
		return checkedKey(name, macro :Array<Bool>);
	}

	/**
		The value that the factory macros expand to. It is private, so a key
		always comes from a factory, which checks the name and fixes `T`.

		The `cast` is the identity conversion of the abstract from its own
		underlying `String`, so it cannot hide a wrong value. It leaves the bare
		literal in the typed AST; an inline constructor (`this = name`) would
		leave a block that a non-inline `final` key prints as `begin ... end`.
	**/
	static inline function fromCheckedName<T>(name:String):SessionKey<T> {
		return cast name;
	}

	#if macro
	/** The session keys that Rails writes itself; a typed key must not overwrite them. **/
	static final RAILS_OWNED_NAMES = ["session_id", "_csrf_token", "flash"];

	static final NAME_PATTERN = ~/^[a-z_][a-z0-9_]*$/;

	/**
		Checks the Rails name and returns the typed key. The result is the
		literal under an identity cast, so the compiler can still read the name
		where the key is used.
	**/
	static function checkedKey(name:Expr, valueType:ComplexType):Expr {
		var value = switch (name.expr) {
			case EConst(CString(text, _)): text;
			case _:
				Context.error("SessionKey needs the Rails name as a string literal, for example SessionKey.int(\"user_id\"), so the compiler can emit session[:user_id] and readers can find every use.",
					name.pos);
				"";
		}
		if (!NAME_PATTERN.match(value)) {
			var rule = "Write the key as Ruby code writes it: lowercase letters, digits, and underscores, for example \"user_id\". Upper-case letters are rejected because the deprecated String keys turned \"lastTodoTitle\" into :last_todo_title.";
			Context.error("SessionKey name \"" + value + "\" is not a Rails session key name. " + rule, name.pos);
		}
		if (RAILS_OWNED_NAMES.indexOf(value) >= 0) {
			Context.error("Rails writes the session key \"" + value + "\" itself; a SessionKey must not overwrite it. Choose another name.", name.pos);
		}
		var keyType:ComplexType = macro :rails.action_controller.SessionKey<$valueType>;
		return macro @:pos(name.pos) (@:privateAccess rails.action_controller.SessionKey.fromCheckedName($v{value}) : $keyType);
	}
	#end
}
