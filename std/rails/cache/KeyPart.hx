package rails.cache;

#if macro
// The macro of `CacheKey` needs only the name of the type. The Ruby types below do not compile for a macro.
typedef KeyPart = String;
#else

/**
	A value that Rails can turn into a part of a cache key: a model, a relation,
	a text, a number, a locale, or a list of parts.

	A model gives `todos/1-20260314120000`, with its id and `updated_at`, so a
	saved change gives another key. The carrier is `Dynamic` because the Ruby
	values have no common type. A `KeyPart` has no fields, so nothing can read it.
**/
abstract KeyPart(Dynamic) from String from Int from ruby.Symbol from rails.i18n.Locale from Array<KeyPart> {
	@:from static inline function ofRelation<TModel, TCriteria>(relation:rails.active_record.Relation<TModel, TCriteria>):KeyPart {
		return cast relation;
	}

	@:from static inline function ofModel<T>(model:rails.active_record.Base<T>):KeyPart {
		return cast model;
	}
}
#end
