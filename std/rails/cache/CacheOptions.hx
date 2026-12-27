package rails.cache;

import rails.active_support.Duration;

/** The options of `Rails.cache.fetch` and `write`, with the meaning that Rails gives them. **/
typedef CacheOptions = {
	/** The entry is gone after this time. **/
	@:optional var expiresIn:Duration;

	/**
		For this long after the end of `expiresIn`, one process computes the value
		again and the others still get the old one. It does nothing without
		`expiresIn`.
	**/
	@:optional var raceConditionTtl:Duration;

	/** Computes the value and writes it, also when the cache has one. Only for `fetch`. **/
	@:optional var force:Bool;
}
