package rails;

/** The Ruby module `Rails`: the services of the running app. **/
@:native("Rails")
extern class Rails {
	/** The cache store of the app (`config.cache_store`). **/
	public static var cache(default, never):rails.cache.CacheStore;
}
