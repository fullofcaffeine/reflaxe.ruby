import rails.cache.CacheKey;

class Note {}

typedef Row = {
	var title:String;
	var ?open:() -> Void;
}

enum Step {
	Named(by:Note);
}

class Main {
	static function main() {
		final note:CacheKey<Note> = CacheKey.named("note");
		final row:CacheKey<Array<Row>> = CacheKey.named("row");
		final step:CacheKey<Step> = CacheKey.named("step");
		final any:CacheKey<Dynamic> = CacheKey.named("any");
		final nothing:CacheKey<Null<Int>> = CacheKey.named("nothing");
		final untypedKey = CacheKey.named("untyped");
		final wrongName:CacheKey<Int> = CacheKey.named("Wrong name");
	}
}
