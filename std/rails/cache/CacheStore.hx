package rails.cache;

/**
	The cache of the app, `Rails.cache`, with typed entries. See `CacheKey`.

	```haxe
	Rails.cache.fetch(BoardCache.openCount, {expiresIn: 10.minutes()}, () -> Todo.open().count());
	```

	A development app uses a cache only after `bin/rails dev:cache`, and a test
	uses none, so each call must also work when the cache keeps nothing.
**/
@:native("ActiveSupport::Cache::Store")
extern class CacheStore {
	/** The stored value, or the result of `compute`, which Rails then stores. **/
	@:rubyBlockArg
	@:rubyBlockYieldsMore
	overload function fetch<T>(key:CacheKey<T>, compute:() -> T):T;

	@:rubyKwargs
	@:rubyBlockArg
	@:rubyBlockYieldsMore
	overload function fetch<T>(key:CacheKey<T>, options:CacheOptions, compute:() -> T):T;

	/** The stored value, or null. **/
	function read<T>(key:CacheKey<T>):Null<T>;

	overload function write<T>(key:CacheKey<T>, value:T):Bool;

	@:rubyKwargs
	overload function write<T>(key:CacheKey<T>, value:T, options:CacheOptions):Bool;

	/** Removes the entry, and returns true when there was one. **/
	function delete<T>(key:CacheKey<T>):Bool;

	@:native("exist?")
	function exists<T>(key:CacheKey<T>):Bool;
}
