package rails.action_controller;

/**
	Typed facade for the Rails controller `session`.

	Each call takes a `SessionKey<T>`, so the value type and the Rails name of
	a key are declared once and checked wherever the key is used:

	```haxe
	session().set(TodoSession.lastViewedTodoId, todo.id); // session[:last_viewed_todo_id] = todo.id
	var id:Null<Int> = session().get(TodoSession.lastViewedTodoId);
	session().delete(TodoSession.lastViewedTodoId);
	```

	The compiler lowers the calls to the Rails hash operations on the session,
	as it does for `flash` and `cookies()`. `get` and `delete` return `null`
	when the session has no value for the key.

	**Compatibility.** Earlier releases typed `session()` as
	`KeyValueStore<Dynamic>`, with `String` keys and `Dynamic` values. Those
	calls still compile in major 1, with a deprecation warning (`WDeprecated`),
	and still emit the same Ruby (a literal key such as `"lastTodoTitle"`
	becomes `:last_todo_title`). The store is still a `KeyValueStore<Dynamic>`,
	so code that keeps it in such a variable compiles too.
	`-D reflaxe_ruby_strict_session_values` removes the `String` forms and the
	`KeyValueStore<Dynamic>` parent, so only typed keys compile.

	The `overload` declarations are how a Haxe extern class gives one Ruby
	method several typed signatures: the call picks the signature by its
	argument types, and `@:deprecated` applies only to the signature it marks.
**/
extern class SessionStore extends SessionStoreParent {
	/** The value stored under `key`, or `null`. Lowers to `session[:name]`. **/
	overload function get<T>(key:SessionKey<T>):Null<T>;

	/** Stores `value` under `key` and returns it. Lowers to `session[:name] = value`. **/
	overload function set<T>(key:SessionKey<T>, value:T):T;

	/** Removes `key` and returns its value, or `null`. Lowers to `session.delete(:name)`. **/
	overload function delete<T>(key:SessionKey<T>):Null<T>;

	#if !reflaxe_ruby_strict_session_values
	@:deprecated("session().get(\"name\") returns an unchecked Dynamic value. Declare the key once with its value type, for example static inline final userId = SessionKey.int(\"user_id\"), and call session().get(userId). -D reflaxe_ruby_strict_session_values makes this an error.")
	overload override function get(key:String):Null<Dynamic>;

	@:deprecated("session().set(\"name\", value) stores a value that the Rails session may not keep: the default cookie store serializes it as JSON, so an object comes back as a Hash on the next request. Declare the key once with the SessionKey factory for its value type (String, Int, Float, Bool, or an array of one), and call session().set(key, value). -D reflaxe_ruby_strict_session_values makes this an error.")
	overload override function set(key:String, value:Dynamic):Dynamic;

	@:deprecated("session().delete(\"name\") returns an unchecked Dynamic value. Declare the key once with a SessionKey factory, and call session().delete(key). -D reflaxe_ruby_strict_session_values makes this an error.")
	overload override function delete(key:String):Null<Dynamic>;
	#end
}

/**
	The parent of `SessionStore`: `KeyValueStore<Dynamic>`, the type that
	earlier releases returned from `session()`, so code that stores the session
	in such a variable keeps compiling. The strict define replaces it with an
	empty class, so a typed key is the only way in.
**/
#if reflaxe_ruby_strict_session_values
private extern class SessionStoreParent {}
#else
private typedef SessionStoreParent = KeyValueStore<Dynamic>;
#end
