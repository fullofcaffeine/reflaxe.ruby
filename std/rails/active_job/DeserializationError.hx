package rails.active_job;

/**
	Typed extern for `ActiveJob::DeserializationError`.

	Use this with `discardOn(DeserializationError)` or `retryOn(...)` so the
	ActiveJob lifecycle DSL can read the `@:native` Ruby constant at compile
	time instead of requiring a repeated string literal.
**/
@:native("ActiveJob::DeserializationError")
extern class DeserializationError extends ruby.StandardError {
	/**
		Raises Rails' own `ActiveJob::DeserializationError`, so that
		`discardOn(DeserializationError)` or `retryOn(...)` applies.

		Rails gives this error no message parameter: it always wraps another
		exception, the one Ruby is rescuing when the error is raised. The two
		forms follow that rule.

		Inside a `catch`, call it with no argument. Rails wraps the caught
		exception, as it does for its own argument deserialization:

		```haxe
		try {
			account = Account.find(accountId);
		} catch (error:RecordNotFound) {
			DeserializationError.raise();
		}
		```

		The Ruby output is `raise ActiveJob::DeserializationError` in the
		`rescue`. Outside a `catch` Ruby has no exception to wrap, and Rails
		fails with a `NoMethodError` instead.

		When there is no exception to wrap, give the cause as a message:

		```haxe
		DeserializationError.raise("account " + accountId + " is gone");
		```

		The Ruby output raises the message first and raises the Rails error
		from the `rescue`, so its `message` is
		`Error while trying to deserialize arguments: account 7 is gone`.
	**/
	public static function raise(?message:String):Void;
}
