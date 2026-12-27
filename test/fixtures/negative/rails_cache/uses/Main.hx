import rails.Rails;
import rails.cache.CacheKey;

class Main {
	static inline final count:CacheKey<Int> = CacheKey.named("count");

	static function main() {
		var text:String = Rails.cache.read(count);
		Rails.cache.write(count, "3");
		Rails.cache.read("count");
	}
}
